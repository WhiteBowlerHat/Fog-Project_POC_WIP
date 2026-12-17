// What Hermes asks of a messaging service, whatever it is (Telegram, email):
// the chats, their messages, sending text and files. The screens, the secret
// detector and the notifications only know this interface.
import 'package:flutter/foundation.dart';

import '../engine/container.dart' show fogExtension;
import '../ui/strings.dart';

class ChatEntry {
  final int id;
  final String title;
  final String? subtitle; // the email address (shown under the name)
  final bool private;
  final bool deleted; // a private chat with a deleted account ("Deleted Account")
  final int photoFileId; // small profile picture (0: none)
  final Uint8List? thumb; // tiny blurred picture, shown until the photo is downloaded
  final ChatMessage? last; // last message of the chat
  const ChatEntry(this.id, this.title, this.private,
      {this.subtitle, this.deleted = false, this.photoFileId = 0, this.thumb, this.last});

  ChatEntry withLast(ChatMessage m) => ChatEntry(id, title, private,
      subtitle: subtitle, deleted: deleted, photoFileId: photoFileId, thumb: thumb, last: m);
}

/// What the notifications need to know about a chat.
class ChatInfo {
  final String title;
  final bool muted; // muted in the service
  final bool channel;
  const ChatInfo(this.title, {this.muted = false, this.channel = false});
}

enum ContentKind { text, document, photo, other }

/// A message of a chat, reduced to what Fog shows.
class ChatMessage {
  final int id;
  final int chatId;
  final DateTime date;
  final bool outgoing;
  final bool pending; // still being sent
  final int senderUserId; // 0 when sent on behalf of a chat
  final ContentKind kind;
  final String text; // the text, or the caption of a document / photo
  final String fileName; // document name ('' otherwise)
  final int fileId; // document, or largest size of a photo (0 otherwise)
  final int size;
  final String other; // kind of content when [kind] is other: sticker, video...
  final int albumId; // messages sent together share it (0: alone)
  final String? warning; // key of a warning to show with the message (Strings)
  const ChatMessage({
    required this.id,
    required this.chatId,
    required this.date,
    required this.outgoing,
    this.pending = false,
    this.senderUserId = 0,
    required this.kind,
    this.text = '',
    this.fileName = '',
    this.fileId = 0,
    this.size = 0,
    this.other = '',
    this.albumId = 0,
    this.warning,
  });

  String get _lower => fileName.toLowerCase();

  /// A PNG sent as a file (lossless): may hide a Fog message.
  bool get isPngFile => kind == ContentKind.document && _lower.endsWith('.png');

  /// A .fog container (first messaging format).
  bool get isFogFile => kind == ContentKind.document && _lower.endsWith(fogExtension);

  bool get mayHide => isPngFile || isFogFile;

  /// Shown as a picture in the chat.
  bool get isImage =>
      kind == ContentKind.photo ||
      (kind == ContentKind.document && RegExp(r'\.(png|jpe?g|webp|gif|bmp)$').hasMatch(_lower));
}

/// [ChatMessage.warning] of a message whose sender is forged: no notification.
const forgedSender = 'mail_sender_failed';

/// An error of the service: its own words (e.g. Telegram's PHONE_CODE_INVALID),
/// or, when [key] is given, a sentence of Fog (Strings).
class ServiceError implements Exception {
  final String message;
  final String? key;
  final Map<String, Object> args;
  const ServiceError(this.message, {this.key, this.args = const {}});
  @override
  String toString() => message;
}

abstract class ChatService extends ChangeNotifier {
  /// Messages arriving (or being sent) while the app is open.
  Stream<ChatMessage> get newMessages;

  /// (old id, message) when a message being sent got its final id.
  Stream<(int, ChatMessage)> get replacedMessages;

  /// (chat id, message ids) deleted.
  Stream<(int, List<int>)> get deletedMessages;

  Future<List<ChatEntry>> chats({int limit = 200});
  Future<ChatInfo> chatInfo(int chatId);

  /// The last messages of a chat, most recent first (`before`: older than this id).
  Future<List<ChatMessage>> history(int chatId, {int before = 0, int count = 60});

  /// The chat is on screen, or not anymore.
  Future<void> openChat(int chatId) async {}
  Future<void> closeChat(int chatId) async {}
  Future<void> markRead(int chatId, List<int> ids);

  /// Name of a member of a group.
  Future<String> userName(int userId) async => '';

  Future<void> sendText(int chatId, String text);

  /// Sends files as they are (never recompressed); `caption`: visible text.
  Future<void> sendFiles(int chatId, List<(String, Uint8List)> files, {String caption = ''});

  /// Downloads a file if needed and returns its local path.
  Future<String> downloadPath(int fileId);

  /// The first `bytes` of a file.
  Future<Uint8List> downloadPrefix(int fileId, int bytes);

  /// The local path of a small file (profile picture), or null.
  Future<String?> smallFile(int fileId) async => null;

  /// Title of the service's errors (Strings, with {error}).
  String get errorKey;

  /// Sentences shown above the composer in clear mode (Strings).
  List<String> get clearNotices => const [];

  /// Images with more pixels are made smaller before hiding a secret in them.
  int? get maxCoverPixels => null;

  /// A message of an unknown chat: read the list of chats again?
  bool get newChatsAppear => false;

  /// The files sent together are one message for the notifications (an email).
  bool get oneMessagePerAlbum => false;

  /// An error in the user's language.
  String describe(Strings t, ServiceError e) =>
      e.key != null ? t(e.key!, e.args) : t(errorKey, {'error': e.message});
}
