// A chat in Fog (Telegram or email): the ordinary messages, in clear, and from time to
// time an image hiding a secret message, found and read automatically with the
// chat's key. The composer sends clear text, or (lock on) a secret message
// hidden in an image, with an optional visible caption.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/fog_engine.dart';
import '../messaging/chat_service.dart';
import '../ui/app_state.dart';
import '../ui/covers.dart';
import '../ui/engine_runner.dart';
import '../ui/output.dart';
import '../ui/strings.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'fog_store.dart';
import 'key_page.dart';
import 'secret_detector.dart';

class ConversationPage extends StatefulWidget {
  final AppState state;
  final ChatService service;
  final SecretDetector secrets;
  final ChatEntry chat;
  const ConversationPage({
    super.key,
    required this.state,
    required this.service,
    required this.secrets,
    required this.chat,
  });

  @override
  State<ConversationPage> createState() => _ConversationPageState();
}

class _ConversationPageState extends State<ConversationPage> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  String? _key;
  List<ChatMessage>? _messages; // most recent first
  final Map<int, Reveal> _reveals = {}; // message id -> what it hides
  final Set<int> _shown = {}; // secrets uncovered by a tap
  final Set<int> _requested = {}; // older images the user asked to search
  final Map<int, Future<String>> _images = {}; // message id -> local path of its picture
  final Map<String, Reveal> _sentSecrets = {}; // file name -> secret we just sent
  final Map<int, String> _names = {}; // user id -> name (groups)
  bool _secretMode = false;
  bool _sending = false;
  bool _loadingOlder = false;
  bool _hasMore = true;
  String? _error;
  final List<StreamSubscription<Object?>> _subs = [];

  Strings get t => widget.state.t;
  ChatService get service => widget.service;
  SecretDetector get secrets => widget.secrets;
  int get chatId => widget.chat.id;

  @override
  void initState() {
    super.initState();
    secrets.openChat = chatId;
    secrets.markSeen(chatId);
    service.openChat(chatId);
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _loadOlder();
    });
    _subs.add(service.newMessages.where((m) => m.chatId == chatId).listen(_onNew));
    _subs.add(service.replacedMessages.where((e) => e.$2.chatId == chatId).listen((e) {
      final (old, m) = e;
      final r = _reveals.remove(old);
      if (r != null) {
        if (r.ids.contains(old)) r.ids..remove(old)..add(m.id);
        _reveals[m.id] = r;
        secrets.remember(m, r);
        if (_shown.remove(old)) _shown.add(m.id);
      }
      _images.remove(old);
      _replace((list) => [for (final x in list) x.id == old ? m : x]);
    }));
    _subs.add(service.deletedMessages.where((e) => e.$1 == chatId).listen((e) {
      _replace((list) => list.where((x) => !e.$2.contains(x.id)).toList());
    }));
    _init();
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _arrival?.cancel();
    if (secrets.openChat == chatId) secrets.openChat = null;
    service.closeChat(chatId);
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _replace(List<ChatMessage> Function(List<ChatMessage>) f) {
    if (!mounted || _messages == null) return;
    setState(() => _messages = f(_messages!));
  }

  Future<void> _init() async {
    _key = await ChatKeys.get(chatId);
    try {
      final list = await service.history(chatId);
      if (!mounted) return;
      setState(() {
        _messages = list;
        _hasMore = list.isNotEmpty;
      });
      _afterLoad(list);
    } on ServiceError catch (e) {
      if (mounted) setState(() => _error = service.describe(t, e));
    }
  }

  Future<void> _loadOlder() async {
    final list = _messages;
    if (_loadingOlder || !_hasMore || list == null || list.isEmpty) return;
    _loadingOlder = true;
    try {
      final older = await service.history(chatId, before: list.last.id);
      if (!mounted) return;
      final ids = list.map((m) => m.id).toSet();
      setState(() {
        _messages = [...list, ...older.where((m) => !ids.contains(m.id))];
        _hasMore = older.isNotEmpty;
      });
      _afterLoad(older);
    } on ServiceError {
      // try again on the next scroll
    } finally {
      _loadingOlder = false;
    }
  }

  /// Marks as read, finds the senders' names and looks for secrets.
  void _afterLoad(List<ChatMessage> list) {
    service.markRead(chatId, [for (final m in list) if (!m.outgoing) m.id]);
    if (!widget.chat.private) {
      for (final id in {for (final m in list) if (!m.outgoing && m.senderUserId != 0) m.senderUserId}) {
        if (_names.containsKey(id)) continue;
        _names[id] = '';
        service.userName(id).then((n) {
          if (mounted) setState(() => _names[id] = n);
        });
      }
    }
    _checkAll(list);
  }

  /// Within the period chosen in the settings, or asked by the user.
  bool _searchable(ChatMessage m) => widget.state.inDecryptWindow(m.date) || _requested.contains(m.id);

  /// Checks the messages that may hide something, most recent first (the
  /// images of a secret spread over many are put together first). Messages
  /// older than the period of the settings are left alone.
  Future<void> _checkAll(List<ChatMessage> list, {bool again = false}) async {
    final todo = list.where((m) => m.mayHide && _searchable(m)).toList();
    await secrets.learn(todo);
    for (final m in todo) {
      if (!mounted) return;
      if (again || !_reveals.containsKey(m.id)) await _check(m);
    }
  }

  /// Checks a message and gives the result to every image of its secret.
  Future<void> _check(ChatMessage m, {bool confirmed = false}) async {
    if (!m.outgoing && !confirmed && secrets.arriving(chatId)) return; // more images coming (see _onNew)
    final r = await secrets.check(m, confirmed: confirmed);
    if (!mounted) return;
    setState(() {
      _reveals[m.id] = r;
      for (final id in r.ids) {
        _reveals[id] = r;
      }
    });
  }

  Timer? _arrival;

  void _onNew(ChatMessage m) {
    if (!mounted) return;
    final sent = m.outgoing ? _sentSecrets.remove(m.fileName) : null;
    setState(() {
      _messages = [m, ...?_messages?.where((x) => x.id != m.id)];
      if (sent != null) {
        sent.ids.add(m.id);
        _reveals[m.id] = sent;
        _shown.add(m.id);
      }
    });
    if (sent != null) {
      secrets.remember(m, sent);
    } else if (m.mayHide && !m.outgoing) {
      // more images of the same secret may be coming: check once none comes anymore
      _afterLoad([m]);
      _arrival?.cancel();
      _arrival = Timer(SecretDetector.arrivalDelay + const Duration(milliseconds: 200), () {
        final pending = [...?_messages?.where((x) => x.mayHide && !x.outgoing && _reveals[x.id]?.isSecret != true)];
        _checkAll(pending, again: true);
      });
    } else {
      _afterLoad([m]);
    }
  }

  // --- key -------------------------------------------------------------------
  /// Opens the key screen (QR code or password); reads the key again after.
  Future<bool> _setKey() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => KeyPage(state: widget.state, chat: widget.chat)));
    final k = await ChatKeys.get(chatId);
    if (!mounted) return false;
    if (k != _key) {
      secrets.forgetChat(chatId);
      setState(() {
        _key = k;
        _reveals.clear(); // read again with the new key
        _shown.clear();
      });
      if (k != null) _checkAll([...?_messages], again: true);
    }
    return k != null;
  }

  // --- sending ---------------------------------------------------------------
  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || _sending) return;
    if (_secretMode) return _sendSecret(text);
    setState(() => _sending = true);
    try {
      await service.sendText(chatId, text);
      _text.clear();
    } on ServiceError catch (e) {
      if (mounted) await showFogMessage(context, t('send'), service.describe(t, e), kind: MessageKind.error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _toggleSecret() async {
    if (!_secretMode && _key == null && !await _setKey()) return;
    setState(() => _secretMode = !_secretMode);
  }

  Future<void> _sendSecret(String text) => _hide(textMessageName, encodeText(text), text: text);

  /// Secret mode: hides files in images (several files go in one .zip).
  Future<void> _hideFile() async {
    if (_key == null && !await _setKey()) return;
    final files = await FilePicker.pickFiles();
    if (files.isEmpty || !mounted) return;
    if (files.length == 1) {
      return _hide(files.single.name, await files.single.readAsBytes());
    }
    final archive = Archive();
    final names = <String>{};
    for (final f in files) {
      var name = f.name;
      for (var i = 2; !names.add(name); i++) {
        final (stem, ext) = splitName(f.name);
        name = '${stem}_$i${ext.isEmpty ? '' : '.$ext'}';
      }
      archive.add(ArchiveFile.bytes(name, await f.readAsBytes()));
    }
    final d = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    await _hide('fichiers_${d.year}${two(d.month)}${two(d.day)}_${two(d.hour)}${two(d.minute)}.zip',
        Uint8List.fromList(ZipEncoder().encodeBytes(archive)));
  }

  /// Hides a text (sent as message.txt) or a file in images chosen in the
  /// sheet, then sends them all, in the albums or emails the service allows.
  Future<void> _hide(String fileName, Uint8List data, {String? text}) async {
    final key = _key;
    if (key == null) {
      await _setKey();
      return;
    }
    final bits = requiredBits(fileName, data.length);
    final choice = await showModalBottomSheet<(List<InputImage>, String)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SecretSheet(
          t: t, bits: bits, maxPixels: service.maxCoverPixels, what: text != null ? null : '$fileName · ${t.size(data.length * 8)}'),
    );
    if (choice == null || !mounted) return;
    final (covers, caption) = choice;
    final outcome = await runEngineJob(context, t, title: t('progress_encrypt'), job: {
      'op': 'hide',
      'key': key,
      'fileName': fileName,
      'data': data,
      'images': [for (final c in covers) [c.name, c.bytes]],
      'storeNonce': true,
      'extensions': extensionsFor(convertibleFormats.keys).toList(),
    });
    if (!mounted) return;
    if (outcome.kind == OutcomeKind.cancelled) return;
    if (outcome.kind == OutcomeKind.error) {
      await showFogMessage(context, t('send'), errorText(t, outcome), kind: MessageKind.error);
      return;
    }
    setState(() => _sending = true);
    try {
      // named like photos taken a second apart
      final now = DateTime.now();
      final files = <(String, Uint8List)>[];
      final reveal = text != null
          ? Reveal(SecretStatus.secret, text: text, ids: <int>{})
          : Reveal(SecretStatus.secret, fileName: fileName, data: data, ids: <int>{});
      for (final (i, e) in (outcome.result['images'] as List).indexed) {
        final name = secretImageName(now.add(Duration(seconds: i)));
        _sentSecrets[name] = reveal;
        files.add((name, e[1] as Uint8List));
      }
      await service.sendFiles(chatId, files, caption: caption);
      if (text != null) _text.clear();
      if (mounted) setState(() => _secretMode = false); // back to clear messages
    } on ServiceError catch (e) {
      if (mounted) await showFogMessage(context, t('send'), service.describe(t, e), kind: MessageKind.error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// Clear mode: sends files as they are (images stay lossless), several at once.
  Future<void> _attach() async {
    final files = await FilePicker.pickFiles();
    if (files.isEmpty || !mounted) return;
    setState(() => _sending = true);
    try {
      await service.sendFiles(chatId, [for (final f in files) (f.name, await f.readAsBytes())], caption: _text.text.trim());
      _text.clear();
    } on ServiceError catch (e) {
      if (mounted) await showFogMessage(context, t('send'), service.describe(t, e), kind: MessageKind.error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // --- screen ----------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    final messages = _messages;
    final groups = _groups(messages ?? const []);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: FogColors.banner,
        foregroundColor: Colors.white,
        title: widget.chat.subtitle == null
            ? Text(widget.chat.title, overflow: TextOverflow.ellipsis)
            : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(widget.chat.title, overflow: TextOverflow.ellipsis),
                Text(widget.chat.subtitle!,
                    overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: FogColors.dim)),
              ]),
        actions: [
          IconButton(
            tooltip: _key == null ? t('set_key') : t('change_key'),
            icon: Icon(_key == null ? Icons.key_off_outlined : Icons.key,
                color: _key == null ? FogColors.dim : FogColors.accent),
            onPressed: _setKey,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_error!, style: const TextStyle(color: FogColors.error)),
            ),
          Expanded(
            child: messages == null
                ? const Center(child: CircularProgressIndicator())
                : messages.isEmpty
                    ? Center(child: Text(t('no_messages'), style: const TextStyle(color: FogColors.dim)))
                    : ListView.builder(
                        controller: _scroll,
                        reverse: true, // the most recent at the bottom
                        padding: const EdgeInsets.all(12),
                        itemCount: groups.length,
                        itemBuilder: (_, i) => _bubble(groups[i]),
                      ),
          ),
          if (widget.chat.deleted)
            // Nobody to write to any more: read-only (old secrets stay readable).
            Container(
              key: const Key('read_only'),
              width: double.infinity,
              color: FogColors.field,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(children: [
                const Icon(Icons.person_off_outlined, size: 18, color: FogColors.dim),
                const SizedBox(width: 10),
                Expanded(child: Text(t('read_only_deleted'), style: const TextStyle(fontSize: 13, color: FogColors.dim))),
              ]),
            )
          else
            _composer(),
        ]),
      ),
    );
  }

  /// Messages sent together (an album) make one bubble; each group is in
  /// chronological order, the groups most recent first.
  static List<List<ChatMessage>> _groups(List<ChatMessage> messages) {
    final out = <List<ChatMessage>>[];
    for (final m in messages) {
      if (m.albumId != 0 && out.isNotEmpty && out.last.first.albumId == m.albumId) {
        out.last.insert(0, m);
      } else {
        out.add([m]);
      }
    }
    return out;
  }

  String _time(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final now = DateTime.now();
    final today = d.year == now.year && d.month == now.month && d.day == now.day;
    return today ? '${two(d.hour)}:${two(d.minute)}' : '${two(d.day)}/${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
  }

  Widget _bubble(List<ChatMessage> group) {
    final first = group.first, last = group.last;
    final r = group.map((m) => _reveals[m.id]).firstWhere((x) => x != null, orElse: () => null);
    final secret = r?.isSecret ?? false;
    final hides = _key != null && group.any((m) => m.mayHide);
    final searchable = group.any(_searchable);
    final checking = r == null && hides && searchable;
    final offer = r == null && hides && !searchable; // older than the period: on request
    final pictures = group.where((m) => m.isImage && m.fileId != 0).toList();
    final captions = [for (final m in group) if (m.text.isNotEmpty) m.text];
    final warning = group.map((m) => m.warning).firstWhere((x) => x != null, orElse: () => null);
    final children = <Widget>[
      if (warning != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: _note(warning == forgedSender ? Icons.gpp_bad : Icons.gpp_maybe_outlined, t(warning),
              color: warning == forgedSender ? FogColors.warning : FogColors.dim),
        ),
      if (!first.outgoing && !widget.chat.private && (_names[first.senderUserId] ?? '').isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(_names[first.senderUserId]!,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: FogColors.accent)),
        ),
      if (pictures.length == 1) _picture(pictures.single, 260, 320),
      if (pictures.length > 1)
        Wrap(spacing: 4, runSpacing: 4, children: [for (final m in pictures) _picture(m, 124, 124, square: true)]),
      for (final m in group)
        if (m.kind == ContentKind.document && !m.isImage) _fileRow(m),
      for (final m in group)
        if (m.kind == ContentKind.other)
          Text('[${t('kind_${m.other}')}]',
              style: const TextStyle(fontStyle: FontStyle.italic, color: Color(0xCCFFFFFF))),
      for (final c in captions)
        Padding(
          padding: EdgeInsets.only(top: first.kind == ContentKind.text ? 0 : 6),
          child: SelectableText(c, style: const TextStyle(fontSize: 15, height: 1.3)),
        ),
      if (secret && _ownsSecret(group, r!)) _secretBox(group, r),
      if (secret && !_ownsSecret(group, r!)) _note(Icons.lock, t('secret_part')),
      if (r?.status == SecretStatus.wrongKey) _note(Icons.lock_outline, t('secret_wrong_key')),
      if (r?.status == SecretStatus.large && _ownsSecret(group, r!)) _largeBox(group, r),
      if (offer)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: InkWell(
            onTap: () {
              setState(() => _requested.addAll(group.map((m) => m.id)));
              _checkAll(group);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.search, size: 15, color: FogColors.accent),
                const SizedBox(width: 5),
                Flexible(
                    child: Text(t('search_secret'),
                        style: const TextStyle(fontSize: 12, color: FogColors.accent, fontWeight: FontWeight.w600))),
              ]),
            ),
          ),
        ),
      if (checking)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5)),
            const SizedBox(width: 6),
            Text(t('checking'), style: const TextStyle(fontSize: 11, color: Color(0xB3FFFFFF))),
          ]),
        ),
    ];
    return Align(
      alignment: first.outgoing ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.82),
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 7),
        decoration: BoxDecoration(
          color: first.outgoing ? FogColors.accent.withValues(alpha: 0.32) : FogColors.panel,
          border: secret ? Border.all(color: FogColors.accent, width: 1.5) : null,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: children),
          ),
          const SizedBox(height: 3),
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (secret) ...[const Icon(Icons.lock, size: 11, color: FogColors.accent), const SizedBox(width: 4)],
            Text(_time(last.date), style: const TextStyle(fontSize: 11, color: Color(0xB3FFFFFF))),
            if (group.any((m) => m.pending)) ...[
              const SizedBox(width: 4),
              const Icon(Icons.schedule, size: 11, color: Color(0xB3FFFFFF)),
            ],
          ]),
        ]),
      ),
    );
  }

  Widget _picture(ChatMessage m, double maxW, double maxH, {bool square = false}) {
    final path = _images[m.id] ??= service.downloadPath(m.fileId);
    return FutureBuilder<String>(
      future: path,
      builder: (_, snap) {
        if (snap.hasError) return _fileRow(m);
        if (!snap.hasData) {
          return Container(
            width: square ? maxW : 220,
            height: square ? maxH : 160,
            color: FogColors.field,
            alignment: Alignment.center,
            child: const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        final image = Image.file(File(snap.data!),
            cacheWidth: square ? 300 : 600,
            fit: square ? BoxFit.cover : BoxFit.contain,
            errorBuilder: (_, _, _) => _fileRow(m));
        return square
            ? SizedBox(width: maxW, height: maxH, child: image)
            : ConstrainedBox(constraints: BoxConstraints(maxWidth: maxW, maxHeight: maxH), child: image);
      },
    );
  }

  Widget _fileRow(ChatMessage m) => Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.insert_drive_file_outlined, size: 20),
          const SizedBox(width: 6),
          Flexible(child: Text('${m.fileName} · ${t.size(m.size * 8)}', overflow: TextOverflow.ellipsis)),
        ]),
      );

  /// A big secret: decrypted only after a warning (data, memory, time).
  Widget _largeBox(List<ChatMessage> group, Reveal r) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        color: const Color(0x66000000),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.warning_amber_rounded, size: 16, color: FogColors.warning),
            const SizedBox(width: 6),
            Flexible(
              child: Text(t('secret_large', {'n': r.ids.length, 'size': t.size(r.bytes * 8)}),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: FogColors.warning)),
            ),
          ]),
          const SizedBox(height: 8),
          SharpButton(t('decrypt_large'), icon: Icons.lock_open, onPressed: () => _confirmLarge(group, r)),
        ]),
      );

  Future<void> _confirmLarge(List<ChatMessage> group, Reveal r) async {
    final ok = await confirmFog(
        context, t('large_title'), t('large_question', {'n': r.ids.length, 'size': t.size(r.bytes * 8)}),
        yes: t('decrypt'), no: t('cancel'));
    if (!ok || !mounted) return;
    final m = group.firstWhere((x) => x.mayHide);
    setState(() {
      for (final id in {...r.ids, ...group.map((x) => x.id)}) {
        _reveals.remove(id); // shows "looking for a hidden message..." meanwhile
        _requested.add(id);
      }
    });
    await _check(m, confirmed: true);
  }

  Widget _note(IconData icon, String text, {Color color = FogColors.dim}) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Flexible(child: Text(text, style: TextStyle(fontSize: 12, color: color))),
        ]),
      );

  /// A secret spread over several bubbles (albums) is shown in the newest one.
  static bool _ownsSecret(List<ChatMessage> group, Reveal r) {
    if (r.ids.isEmpty) return true;
    final newest = r.ids.reduce((a, b) => a > b ? a : b);
    return group.any((m) => m.id == newest) || !group.any((m) => r.ids.contains(m.id));
  }

  /// The hidden message, covered until tapped (nobody reads it over your shoulder).
  Widget _secretBox(List<ChatMessage> group, Reveal r) {
    final ids = {...group.map((m) => m.id), ...r.ids};
    final shown = ids.any(_shown.contains);
    final images = r.ids.length > 1 ? r.ids.length : group.where((m) => m.isPngFile).length;
    return GestureDetector(
      onTap: () => setState(() => shown ? _shown.removeAll(ids) : _shown.addAll(ids)),
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        color: const Color(0x66000000),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.lock_open, size: 15, color: FogColors.accent),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                  '${group.first.outgoing ? t('secret_sent') : t('secret_received')}'
                  '${images > 1 ? ' · ${t('in_images', {'n': images})}' : ''}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: FogColors.accent)),
            ),
          ]),
          const SizedBox(height: 6),
          if (!shown)
            Text(t('tap_to_show'), style: const TextStyle(fontSize: 13, color: FogColors.dim))
          else if (r.text != null)
            SelectableText(r.text!, style: const TextStyle(fontSize: 15, height: 1.3))
          else ...[
            Text(t('hidden_file', {'name': r.fileName!, 'size': t.size(r.data!.length * 8)})),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              SharpButton(t('save_file'), icon: Icons.download, onPressed: () => saveFile(r.fileName!, r.data!)),
              Builder(
                builder: (ctx) => SharpButton(t('share_file'),
                    icon: Icons.ios_share, onPressed: () => shareFiles([(r.fileName!, r.data!)], origin: shareOrigin(ctx))),
              ),
            ]),
          ],
        ]),
      ),
    );
  }

  Widget _composer() => Container(
        color: _secretMode ? FogColors.accent.withValues(alpha: 0.22) : FogColors.banner,
        padding: const EdgeInsets.fromLTRB(0, 6, 8, 8),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_secretMode)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 0, 6),
              child: Text(t('secret_mode'), style: const TextStyle(fontSize: 12, color: Color(0xDDFFFFFF))),
            )
          else
            for (final n in service.clearNotices)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 4, 5),
                child: Text(t(n), style: const TextStyle(fontSize: 11, color: FogColors.dim)),
              ),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            SizedBox(
              height: 46,
              width: 42,
              child: IconButton(
                key: const Key('secret_toggle'),
                tooltip: t(_secretMode ? 'secret_off' : 'secret_on'),
                icon: Icon(_secretMode ? Icons.lock : Icons.lock_open,
                    color: _secretMode ? FogColors.accent : FogColors.dim),
                onPressed: _sending ? null : _toggleSecret,
              ),
            ),
            SizedBox(
              height: 46,
              width: 40,
              child: IconButton(
                key: const Key('attach'),
                tooltip: t(_secretMode ? 'hide_file' : 'attach'),
                icon: Icon(Icons.attach_file, color: _secretMode ? FogColors.accent : FogColors.dim),
                onPressed: _sending ? null : (_secretMode ? _hideFile : _attach),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: FogField(
                controller: _text,
                hint: t(_secretMode ? 'secret_hint' : 'write_message'),
                action: TextInputAction.newline,
                multiline: true,
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 52,
              height: 46,
              child: _sending
                  ? const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)))
                  : SharpButton('', icon: _secretMode ? Icons.lock : Icons.send, primary: true, onPressed: _send),
            ),
          ]),
        ]),
      );
}

/// A carrier image chosen for a secret, with its capacity (1 bit per pixel).
class _Cover {
  final InputImage image;
  final int pixels;
  final String original; // name of the file chosen
  const _Cover(this.image, this.pixels, this.original);
}

/// Before sending a secret: the images of the phone that will carry it (as
/// many as wanted) and an optional visible caption.
class _SecretSheet extends StatefulWidget {
  final Strings t;
  final int bits;
  final String? what; // the hidden file (name · size), null for a text
  final int? maxPixels; // bigger images are made smaller
  const _SecretSheet({required this.t, required this.bits, this.what, this.maxPixels});

  @override
  State<_SecretSheet> createState() => _SecretSheetState();
}

class _SecretSheetState extends State<_SecretSheet> {
  final _caption = TextEditingController();
  final List<_Cover> _covers = [];
  String? _problem;

  Strings get t => widget.t;
  int get _capacity => _covers.fold(0, (a, c) => a + c.pixels);
  int get _needed => (widget.bits * 1.05 + 64).ceil();
  bool get _enough => _capacity >= _needed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _choose()); // straight to the images
  }

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  bool _resizing = false;
  bool _resized = false;

  Future<_Cover?> _cover(InputImage im) async {
    try {
      final (w, h) = imageSize(im);
      final most = widget.maxPixels;
      if (most == null || w * h <= most) return _Cover(im, w * h, im.name);
      final small = await shrinkCoverAside(im, most);
      final (sw, sh) = imageSize(small);
      _resized = true;
      return _Cover(small, sw * sh, im.name);
    } catch (_) {
      return null;
    }
  }

  Future<void> _choose() async {
    final exts = extensionsFor(convertibleFormats.keys);
    final files = await FilePicker.pickFiles(
        type: FileType.custom, allowedExtensions: [for (final e in exts) e.substring(1)]);
    if (files.isEmpty || !mounted) return;
    if (widget.maxPixels != null) setState(() => _resizing = true);
    var unreadable = false;
    final added = <_Cover>[];
    for (final f in files) {
      if (_covers.any((c) => c.original == f.name) || added.any((c) => c.original == f.name)) continue;
      final c = await _cover(InputImage(f.name, await f.readAsBytes()));
      if (c == null) {
        unreadable = true;
      } else {
        added.add(c);
      }
    }
    if (!mounted) return;
    setState(() {
      _resizing = false;
      _covers.addAll(added);
      _problem = unreadable ? t('image_unreadable') : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 12 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Icon(Icons.lock, color: FogColors.accent),
              const SizedBox(width: 8),
              Text(t('secret_title'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            ]),
            const SizedBox(height: 6),
            Text(t('secret_explain'), style: const TextStyle(fontSize: 12, color: FogColors.dim)),
            if (widget.what != null)
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(10),
                color: FogColors.field,
                child: Row(children: [
                  const Icon(Icons.insert_drive_file_outlined, size: 20, color: FogColors.accent),
                  const SizedBox(width: 8),
                  Expanded(child: Text(t('hidden_content', {'what': widget.what!}))),
                ]),
              ),
            const SizedBox(height: 12),
            if (_covers.isNotEmpty)
              SizedBox(
                height: _covers.length == 1 ? 200 : 116,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _covers.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (_, i) {
                    final c = _covers[i];
                    final single = _covers.length == 1;
                    return Stack(children: [
                      Container(
                        color: FogColors.field,
                        width: single ? MediaQuery.of(context).size.width - 32 : 116,
                        height: single ? 200 : 116,
                        child: Image.memory(c.image.bytes,
                            cacheWidth: single ? 600 : 240,
                            fit: single ? BoxFit.contain : BoxFit.cover,
                            errorBuilder: (_, _, _) => Center(child: Text(c.image.name))),
                      ),
                      Positioned(
                        right: 0,
                        top: 0,
                        child: Material(
                          color: const Color(0xAA000000),
                          child: InkWell(
                            onTap: () => setState(() => _covers.removeAt(i)),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(Icons.close, size: 18, semanticLabel: t('remove')),
                            ),
                          ),
                        ),
                      ),
                    ]);
                  },
                ),
              ),
            const SizedBox(height: 8),
            Text(
              t('carriers_info', {'n': _covers.length, 'cap': t.size(_capacity), 'need': t.size(_needed)}),
              style: TextStyle(fontSize: 12, color: _enough ? FogColors.success : FogColors.warning),
            ),
            if (_problem != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(_problem!, style: const TextStyle(color: FogColors.warning)),
              ),
            if (_resized)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(t('covers_resized'), style: const TextStyle(fontSize: 12, color: FogColors.dim)),
              ),
            const SizedBox(height: 8),
            if (_resizing)
              const Padding(padding: EdgeInsets.all(8), child: Center(child: CircularProgressIndicator()))
            else
              SharpButton(_covers.isEmpty ? t('choose_images') : t('add_images'),
                  icon: _covers.isEmpty ? Icons.image_outlined : Icons.add, expand: true, onPressed: _choose),
            FieldLabel(t('visible_caption')),
            FogField(controller: _caption, hint: t('visible_caption_hint'), action: TextInputAction.done),
            const SizedBox(height: 16),
            SharpButton(t('send_secret'), icon: Icons.lock, primary: true, expand: true,
                onPressed: !_enough || _resizing
                    ? null
                    : () => Navigator.pop(context, ([for (final c in _covers) c.image], _caption.text.trim()))),
          ]),
        ),
      ),
    );
  }
}
