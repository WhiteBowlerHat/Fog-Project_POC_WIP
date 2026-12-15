// "Messages" tab: Telegram sign-in (and API identifiers in developer builds)
// and the list of chats.
import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../ui/app_state.dart';
import '../ui/strings.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'conversation_page.dart';
import 'fog_store.dart';
import 'key_page.dart';
import 'notifier.dart';
import 'secret_detector.dart';
import 'telegram_service.dart';

class TelegramPage extends StatefulWidget {
  final AppState state;
  final TelegramService service;
  final SecretDetector secrets;
  final MessageNotifier? notifier;

  /// Chat to open once the list is loaded (a tapped notification).
  final int? openChatId;
  const TelegramPage(
      {super.key, required this.state, required this.service, required this.secrets, this.notifier, this.openChatId});

  @override
  State<TelegramPage> createState() => _TelegramPageState();
}

class _TelegramPageState extends State<TelegramPage> {
  final _id = TextEditingController();
  final _hash = TextEditingController();
  final _field = TextEditingController(); // phone, code or password
  final _search = TextEditingController();
  bool _busy = false;
  String? _localError;
  List<TgChat>? _chats;
  Set<int> _withKey = {};
  TgState? _lastState;
  StreamSubscription<SecretFound>? _foundSub;
  StreamSubscription<TgMessage>? _messageSub;
  int? _toOpen;

  TelegramService get tg => widget.service;

  @override
  void initState() {
    super.initState();
    tg.addListener(_onService);
    widget.secrets.addListener(_onSecrets);
    _foundSub = widget.secrets.found.listen(_announce);
    _messageSub = tg.newMessages.listen(_onMessage);
    _toOpen = widget.openChatId;
    _onService();
  }

  @override
  void dispose() {
    tg.removeListener(_onService);
    widget.secrets.removeListener(_onSecrets);
    _foundSub?.cancel();
    _messageSub?.cancel();
    for (final c in [_id, _hash, _field, _search]) {
      c.dispose();
    }
    super.dispose();
  }

  void _onService() {
    if (tg.state != _lastState) {
      _lastState = tg.state;
      _field.clear();
      _localError = null;
      if (tg.state == TgState.ready) _loadChats();
    }
    if (mounted) setState(() {});
  }

  /// A new message: it becomes the chat's last one, the chat goes to the top.
  void _onMessage(TgMessage m) {
    final chats = _chats;
    if (chats == null || !mounted) return;
    final i = chats.indexWhere((c) => c.id == m.chatId);
    if (i < 0) return;
    final c = chats[i];
    setState(() {
      _chats = [
        TgChat(c.id, c.title, c.private, deleted: c.deleted, photoFileId: c.photoFileId, thumb: c.thumb, last: m),
        ...chats.where((x) => x.id != c.id),
      ];
    });
  }

  void _onSecrets() {
    if (mounted) setState(() {});
  }

  /// "Secret message received", wherever the user is in the app.
  void _announce(SecretFound f) {
    if (!mounted) return;
    final t = widget.state.t;
    final chat = _chats?.where((c) => c.id == f.message.chatId).firstOrNull;
    final here = widget.secrets.openChat == f.message.chatId;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 6),
      content: Row(children: [
        const Icon(Icons.lock, color: FogColors.accent, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Text(f.reveal.status == SecretStatus.large
              ? (chat == null || here ? t('secret_large_toast') : t('secret_large_from', {'chat': chat.title}))
              : (chat == null || here
                  ? t('secret_received_toast')
                  : t('secret_received_from', {'chat': chat.title}))),
        ),
      ]),
      action: chat == null || here ? null : SnackBarAction(label: t('open'), onPressed: () => _open(chat)),
    ));
  }

  /// One chat of the list, as big as the buttons of the home screen: picture,
  /// name, last message. A chat with a deleted account is dimmed and opened
  /// read-only (nobody to write to any more).
  Widget _chatTile(Strings t, TgChat c) {
    final hasKey = _withKey.contains(c.id);
    final unread = widget.secrets.unread(c.id);
    final dim = c.deleted;
    final preview = dim ? t('deleted_account') : _preview(t, c.last);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: dim ? FogColors.field : FogColors.button,
        child: InkWell(
          key: dim ? ValueKey('deleted_${c.id}') : ValueKey('chat_${c.id}'),
          onTap: () => _open(c),
          splashColor: FogColors.accent.withValues(alpha: 0.35),
          child: Container(
            constraints: const BoxConstraints(minHeight: 84),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: hasKey && !dim ? FogColors.accent : FogColors.border, width: 4)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(children: [
              _ChatAvatar(chat: c, service: tg),
              const SizedBox(width: 14),
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Text(c.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w600, color: dim ? FogColors.dim : Colors.white)),
                    ),
                    if (c.last != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(_when(c.last!.date), style: const TextStyle(fontSize: 12, color: FogColors.dim)),
                      ),
                  ]),
                  if (preview.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, color: FogColors.dim)),
                  ],
                ]),
              ),
              const SizedBox(width: 10),
              if (unread > 0)
                Container(
                  margin: const EdgeInsets.only(right: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  color: FogColors.accent,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.lock, size: 12),
                    const SizedBox(width: 3),
                    Text('$unread', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  ]),
                ),
              if (dim)
                hasKey ? const Icon(Icons.key, color: FogColors.dim, size: 20) : const SizedBox.shrink()
              else
                Icon(hasKey ? Icons.key : Icons.key_off_outlined,
                    color: hasKey ? FogColors.accent : FogColors.dim, size: 20),
            ]),
          ),
        ),
      ),
    );
  }

  /// "14:32" today, "12/12" before.
  static String _when(DateTime d) {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    if (d.year == now.year && d.month == now.month && d.day == now.day) return '${two(d.hour)}:${two(d.minute)}';
    return '${two(d.day)}/${two(d.month)}';
  }

  static String _preview(Strings t, TgMessage? m) {
    if (m == null) return '';
    final text = m.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final body = switch (m.kind) {
      TgKind.text => text,
      TgKind.photo => text.isEmpty ? t('last_photo') : text,
      TgKind.document => m.fileName.isEmpty ? t('last_file') : m.fileName,
      TgKind.other => text.isEmpty ? t('last_message') : text,
    };
    return m.outgoing ? '${t('last_you')}$body' : body;
  }

  /// Opens a chat; without a key, first offers to set one (not for a
  /// deleted account: the key button stays available inside).
  Future<void> _open(TgChat c) async {
    final t = widget.state.t;
    widget.notifier?.clear(c.id);
    if (!c.deleted && await ChatKeys.get(c.id) == null && mounted) {
      final setKey = await confirmFog(context, t('no_key_title'), t('no_key_question', {'chat': c.title}),
          yes: t('set_key'), no: t('later'));
      if (!mounted) return;
      if (setKey) {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => KeyPage(state: widget.state, chat: c)));
        if (!mounted) return;
      }
    }
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ConversationPage(
          state: widget.state, service: tg, secrets: widget.secrets, chat: c),
    ));
    final keys = await ChatKeys.chatsWithKey();
    if (mounted) setState(() => _withKey = keys);
  }

  Future<void> _loadChats() async {
    try {
      final chats = await tg.chats();
      final keys = await ChatKeys.chatsWithKey();
      if (mounted) {
        setState(() {
          _chats = chats;
          _withKey = keys;
        });
        // a tapped notification: straight to its chat
        final id = _toOpen;
        _toOpen = null;
        final chat = id == null ? null : chats.where((c) => c.id == id).firstOrNull;
        if (chat != null) unawaited(_open(chat));
      }
    } on TgError catch (e) {
      if (mounted) setState(() => _localError = e.message);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _localError = null;
    });
    try {
      await action();
    } on TgError catch (e) {
      _localError = e.message;
    } catch (e) {
      _localError = '$e';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.state.t;
    final error = _localError ?? tg.error;
    final body = switch (tg.state) {
      TgState.notConfigured => _setup(t),
      TgState.starting || TgState.loggingOut => _waiting(t('tg_starting')),
      TgState.waitPhone =>
        _step(t, t('tg_phone'), t('tg_authorize_text'), TextInputType.phone, false, (v) => tg.sendPhone(v)),
      TgState.waitCode => _step(t, t('tg_code'), t('tg_code_sent', {'phone': tg.codeInfo ?? ''}),
          TextInputType.number, false, (v) => tg.sendCode(v)),
      TgState.waitPassword => _step(t, t('tg_password'),
          (tg.passwordHint ?? '').isEmpty ? null : t('tg_hint', {'hint': tg.passwordHint!}),
          TextInputType.visiblePassword, true, (v) => tg.sendPassword(v)),
      TgState.unsupported => _message(t, t('tg_unsupported')),
      TgState.error => _message(t, t('tg_error', {'error': error ?? ''})),
      TgState.ready => _ready(t),
    };
    return Column(children: [
      if (error != null && tg.state != TgState.error)
        Container(
          width: double.infinity,
          color: FogColors.error.withValues(alpha: 0.18),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(t('tg_error', {'error': error}), style: const TextStyle(fontSize: 13)),
        ),
      Expanded(child: body),
    ]);
  }

  Widget _waiting(String text) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(text),
        ]),
      );

  Widget _setup(Strings t) => ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        Text(t('tg_setup_title'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        Text(t('tg_setup_text'), style: const TextStyle(height: 1.4)),
        FieldLabel(t('api_id')),
        FogField(controller: _id, hint: '1234567'),
        FieldLabel(t('api_hash')),
        FogField(controller: _hash, hint: '0123456789abcdef0123456789abcdef', action: TextInputAction.done),
        const SizedBox(height: 22),
        SharpButton(t('save'), icon: Icons.check, primary: true, expand: true, onPressed: _busy
            ? null
            : () {
                final id = int.tryParse(_id.text.trim());
                final hash = _hash.text.trim();
                if (id == null || !RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(hash)) {
                  setState(() => _localError = 'api_id / api_hash');
                  return;
                }
                _run(() => tg.configure(id, hash));
              }),
      ]);

  Widget _step(Strings t, String label, String? info, TextInputType type, bool secret, Future<void> Function(String) send) =>
      ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        Text(t('tg_login_title'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        if (info != null) ...[const SizedBox(height: 8), Text(info, style: const TextStyle(color: FogColors.dim, height: 1.4))],
        FieldLabel(label),
        FogField(
          controller: _field,
          secret: secret,
          showLabel: t('show_key'),
          hideLabel: t('hide_key'),
          action: TextInputAction.done,
          keyboard: type,
        ),
        const SizedBox(height: 22),
        SharpButton(t('next'), icon: Icons.arrow_forward, primary: true, expand: true, onPressed: _busy
            ? null
            : () {
                final v = _field.text.trim();
                if (v.isNotEmpty) _run(() => send(v));
              }),
      ]);

  Widget _message(Strings t, String text) => ListView(padding: const EdgeInsets.all(16), children: [
        Text(text, style: const TextStyle(height: 1.4)),
        const SizedBox(height: 18),
        SharpButton(t('retry'), icon: Icons.refresh, onPressed: () => tg.init()),
        const SizedBox(height: 8),
        SharpButton(t('tg_logout'), icon: Icons.logout, danger: true, onPressed: () => _run(tg.logOut)),
      ]);

  Widget _ready(Strings t) {
    final q = _search.text.trim().toLowerCase();
    final showDeleted = widget.state.showDeletedChats;
    final deletedCount = (_chats ?? const <TgChat>[]).where((c) => c.deleted).length;
    final chats = (_chats ?? const <TgChat>[])
        .where((c) => (showDeleted || !c.deleted) && (q.isEmpty || c.title.toLowerCase().contains(q)))
        .toList();
    return RefreshIndicator(
      onRefresh: _loadChats,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
        Row(children: [
          const Icon(Icons.check_circle, color: FogColors.success, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(t('tg_connected'))),
        ]),
        const SizedBox(height: 12),
        FogField(controller: _search, hint: t('search'), action: TextInputAction.search, onChanged: (_) => setState(() {})),
        if (deletedCount > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(children: [
              const Icon(Icons.person_off_outlined, size: 18, color: FogColors.dim),
              const SizedBox(width: 8),
              Expanded(
                child: Text(t('show_deleted', {'n': deletedCount}),
                    style: const TextStyle(fontSize: 13, color: FogColors.dim)),
              ),
              Switch(
                key: const Key('show_deleted'),
                value: showDeleted,
                onChanged: (v) => setState(() => widget.state.showDeletedChats = v),
              ),
            ]),
          ),
        const SizedBox(height: 8),
        if (_chats == null)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else if (chats.isEmpty)
          Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(t('no_chats'))))
        else
          for (final c in chats) _chatTile(t, c),
      ]),
    );
  }
}

/// Profile picture of a chat: the tiny blurred one at first, then the real
/// one once downloaded (kept by TDLib); initials when there is none.
class _ChatAvatar extends StatefulWidget {
  final TgChat chat;
  final TelegramService service;
  const _ChatAvatar({required this.chat, required this.service});

  static final Map<int, Future<String?>> _paths = {}; // file id -> local path

  @override
  State<_ChatAvatar> createState() => _ChatAvatarState();
}

class _ChatAvatarState extends State<_ChatAvatar> {
  String? _path;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_ChatAvatar old) {
    super.didUpdateWidget(old);
    if (old.chat.photoFileId != widget.chat.photoFileId) {
      _path = null;
      _load();
    }
  }

  Future<void> _load() async {
    final id = widget.chat.photoFileId;
    if (id == 0) return;
    final path = await (_ChatAvatar._paths[id] ??= widget.service.smallFile(id));
    if (path == null) _ChatAvatar._paths.remove(id); // try again next time
    if (mounted && path != null && widget.chat.photoFileId == id) setState(() => _path = path);
  }

  @override
  Widget build(BuildContext context) {
    const size = 52.0;
    final c = widget.chat;
    final Widget child;
    if (_path != null) {
      child = Image.file(File(_path!), fit: BoxFit.cover, width: size, height: size, gaplessPlayback: true);
    } else if (c.thumb != null) {
      child = Image.memory(c.thumb!, fit: BoxFit.cover, width: size, height: size, gaplessPlayback: true);
    } else {
      final letters = c.title.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w.characters.first.toUpperCase()).join();
      child = Container(
        color: c.deleted ? FogColors.border : FogColors.accent.withValues(alpha: 0.55),
        alignment: Alignment.center,
        child: letters.isEmpty
            ? Icon(c.private ? Icons.person_outline : Icons.group_outlined, color: Colors.white)
            : Text(letters, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
      );
    }
    return SizedBox(
      width: size,
      height: size,
      child: Opacity(opacity: c.deleted ? 0.5 : 1, child: child),
    );
  }
}
