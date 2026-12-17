// The list of chats of a messaging service (Telegram, email): search, the last
// message of each chat, its key, the secrets not read yet.
import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../telegram/conversation_page.dart';
import '../telegram/fog_store.dart';
import '../telegram/key_page.dart';
import '../telegram/notifier.dart';
import '../telegram/secret_detector.dart';
import '../ui/app_state.dart';
import '../ui/strings.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'chat_service.dart';

class ChatList extends StatefulWidget {
  final AppState state;
  final ChatService service;
  final SecretDetector secrets;
  final MessageNotifier? notifier;

  /// Chat to open once the list is loaded (a tapped notification).
  final int? openChatId;

  /// "Telegram connected", the email address...
  final String status;
  final String emptyText;

  /// Shown above the chats, e.g. a "New conversation" button; `open` opens a chat.
  final Widget Function(BuildContext context, Future<void> Function(ChatEntry) open)? header;

  const ChatList({
    super.key,
    required this.state,
    required this.service,
    required this.secrets,
    this.notifier,
    this.openChatId,
    required this.status,
    required this.emptyText,
    this.header,
  });

  @override
  State<ChatList> createState() => _ChatListState();
}

class _ChatListState extends State<ChatList> {
  final _search = TextEditingController();
  List<ChatEntry>? _chats;
  String? _error;
  Set<int> _withKey = {};
  StreamSubscription<SecretFound>? _foundSub;
  StreamSubscription<ChatMessage>? _messageSub;
  int? _toOpen;

  @override
  void initState() {
    super.initState();
    widget.secrets.addListener(_onSecrets);
    _foundSub = widget.secrets.found.listen(_announce);
    _messageSub = widget.service.newMessages.listen(_onMessage);
    _toOpen = widget.openChatId;
    _load();
  }

  @override
  void dispose() {
    widget.secrets.removeListener(_onSecrets);
    _foundSub?.cancel();
    _messageSub?.cancel();
    _search.dispose();
    super.dispose();
  }

  /// A new message: it becomes the chat's last one, the chat goes to the top.
  void _onMessage(ChatMessage m) {
    final chats = _chats;
    if (chats == null || !mounted) return;
    final i = chats.indexWhere((c) => c.id == m.chatId);
    if (i < 0) {
      if (widget.service.newChatsAppear) _load();
      return;
    }
    setState(() => _chats = [chats[i].withLast(m), ...chats.where((x) => x.id != m.chatId)]);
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

  Future<void> _load() async {
    try {
      final chats = await widget.service.chats();
      final keys = await ChatKeys.chatsWithKey();
      if (!mounted) return;
      setState(() {
        _chats = chats;
        _withKey = keys;
        _error = null;
      });
      // a tapped notification: straight to its chat
      final id = _toOpen;
      _toOpen = null;
      final chat = id == null ? null : chats.where((c) => c.id == id).firstOrNull;
      if (chat != null) unawaited(_open(chat));
    } on ServiceError catch (e) {
      if (mounted) setState(() => _error = widget.service.describe(widget.state.t, e));
    }
  }

  /// Opens a chat; without a key, first offers to set one (not for a
  /// deleted account: the key button stays available inside).
  Future<void> _open(ChatEntry c) async {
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
      builder: (_) =>
          ConversationPage(state: widget.state, service: widget.service, secrets: widget.secrets, chat: c),
    ));
    final keys = await ChatKeys.chatsWithKey();
    if (!mounted) return;
    setState(() => _withKey = keys);
    if (!(_chats?.any((x) => x.id == c.id) ?? false)) unawaited(_load()); // a conversation just started
  }

  /// One chat of the list, as big as the buttons of the home screen: picture,
  /// name, last message. A chat with a deleted account is dimmed and opened
  /// read-only (nobody to write to any more).
  Widget _tile(Strings t, ChatEntry c) {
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
              _ChatAvatar(chat: c, service: widget.service),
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
                  if (c.subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(c.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: FogColors.dim)),
                  ],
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

  static String _preview(Strings t, ChatMessage? m) {
    if (m == null) return '';
    final text = m.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final body = switch (m.kind) {
      ContentKind.text => text,
      ContentKind.photo => text.isEmpty ? t('last_photo') : text,
      ContentKind.document => m.fileName.isEmpty ? t('last_file') : m.fileName,
      ContentKind.other => text.isEmpty ? t('last_message') : text,
    };
    return m.outgoing ? '${t('last_you')}$body' : body;
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.state.t;
    final q = _search.text.trim().toLowerCase();
    final showDeleted = widget.state.showDeletedChats;
    final all = _chats ?? const <ChatEntry>[];
    final deletedCount = all.where((c) => c.deleted).length;
    final chats = all
        .where((c) =>
            (showDeleted || !c.deleted) &&
            (q.isEmpty || c.title.toLowerCase().contains(q) || (c.subtitle ?? '').contains(q)))
        .toList();
    return Column(children: [
      if (_error != null)
        Container(
          width: double.infinity,
          color: FogColors.error.withValues(alpha: 0.18),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(_error!, style: const TextStyle(fontSize: 13)),
        ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
            Row(children: [
              const Icon(Icons.check_circle, color: FogColors.success, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(widget.status, overflow: TextOverflow.ellipsis)),
            ]),
            const SizedBox(height: 12),
            if (widget.header != null) ...[widget.header!(context, _open), const SizedBox(height: 12)],
            FogField(
                controller: _search, hint: t('search'), action: TextInputAction.search, onChanged: (_) => setState(() {})),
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
            if (_chats == null && _error == null)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else if (_chats == null)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: SharpButton(t('retry'), icon: Icons.refresh, onPressed: () {
                    setState(() => _error = null);
                    _load();
                  }),
                ),
              )
            else if (chats.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                    child: Text(q.isEmpty ? widget.emptyText : t('no_chats'), textAlign: TextAlign.center)),
              )
            else
              for (final c in chats) _tile(t, c),
          ]),
        ),
      ),
    ]);
  }
}

/// Profile picture of a chat: the tiny blurred one at first, then the real
/// one once downloaded (kept by the service); initials when there is none.
class _ChatAvatar extends StatefulWidget {
  final ChatEntry chat;
  final ChatService service;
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
      final letters = c.title
          .trim()
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .take(2)
          .map((w) => w.characters.first.toUpperCase())
          .join();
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
