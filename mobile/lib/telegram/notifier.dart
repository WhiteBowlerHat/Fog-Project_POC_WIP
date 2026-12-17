// Notifications of the messages received (Telegram, email), shown by the phone itself
// (no push server: Fog has none). They work while the app runs, in the
// foreground or in the background, until the system stops it.
//
// A notification only names the chat, never the content of the message
// (secrets stay in the app). One notification per chat, with the count.
import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../messaging/chat_service.dart';
import '../ui/app_state.dart';
import 'secret_detector.dart';

class MessageNotifier {
  final AppState state;

  /// Each messaging service with its detector of secrets.
  final List<SecretDetector> sources;
  final _plugin = FlutterLocalNotificationsPlugin();
  final _taps = StreamController<int>.broadcast();
  final Map<int, int> _counts = {}; // chat id -> messages not seen yet
  final Set<(int, int)> _albums = {}; // files received together: counted once (email)
  final List<StreamSubscription<ChatMessage>> _subs = [];
  bool _ready = false;

  MessageNotifier(this.state, this.sources);

  /// Chat ids of the notifications the user tapped.
  Stream<int> get taps => _taps.stream;

  static const _channelId = 'hermes_messages';

  /// Prepares the notifications; returns the chat of the notification that
  /// launched the app, if any.
  Future<int?> init() async {
    if (!Platform.isAndroid && !Platform.isIOS) return null;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_stat_fog'),
          // asked later, once signed in (not at the first launch)
          iOS: DarwinInitializationSettings(
              requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
        ),
        onDidReceiveNotificationResponse: (r) {
          final id = int.tryParse(r.payload ?? '');
          if (id != null) _taps.add(id);
        },
      );
      _ready = true;
      for (final s in sources) {
        _subs.add(s.service.newMessages.listen((m) => _onMessage(s, m)));
      }
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) return int.tryParse(launch!.notificationResponse?.payload ?? '');
    } catch (e) {
      debugPrint('notifications unavailable: $e');
    }
    return null;
  }

  /// Asks the permission to notify (Android 13+, iOS), once signed in.
  Future<void> askPermission() async {
    if (!_ready) return;
    try {
      if (Platform.isAndroid) {
        await _plugin
            .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
            ?.requestNotificationsPermission();
      } else if (Platform.isIOS) {
        await _plugin
            .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
            ?.requestPermissions(alert: true, badge: false, sound: true);
      }
    } catch (e) {
      debugPrint('notification permission: $e');
    }
  }

  bool get _foreground => WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  Future<void> _onMessage(SecretDetector source, ChatMessage m) async {
    if (m.outgoing || m.pending || !state.notifications) return;
    if (m.warning == forgedSender) return; // would show the name of someone else
    if (m.albumId != 0 && !_albums.add((m.chatId, m.albumId)) && source.service.oneMessagePerAlbum) return;
    // history synchronized after a reconnection: not new for the user
    if (DateTime.now().difference(m.date) > const Duration(minutes: 5)) return;
    if (_foreground && source.openChat == m.chatId) return; // already on screen
    ChatInfo info;
    try {
      info = await source.service.chatInfo(m.chatId);
    } on ServiceError {
      return;
    }
    if (info.muted || info.channel) return;
    final n = _counts[m.chatId] = (_counts[m.chatId] ?? 0) + 1;
    final t = state.t;
    try {
      await _plugin.show(
        id: _notificationId(m.chatId),
        title: info.title,
        body: n == 1 ? t('notif_one') : t('notif_many', {'n': n}),
        payload: '${m.chatId}',
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            t('notif_channel'),
            channelDescription: t('notifications_hint'),
            importance: Importance.high,
            priority: Priority.high,
            category: AndroidNotificationCategory.message,
            visibility: NotificationVisibility.private,
            number: n,
          ),
          iOS: const DarwinNotificationDetails(threadIdentifier: 'hermes'),
        ),
      );
    } catch (e) {
      debugPrint('notification: $e');
    }
  }

  static int _notificationId(int chatId) => chatId.hashCode & 0x7fffffff;

  /// The chat was opened: its notification goes away.
  Future<void> clear(int chatId) async {
    if (_counts.remove(chatId) == null || !_ready) return;
    try {
      await _plugin.cancel(id: _notificationId(chatId));
    } catch (_) {
      // already gone
    }
  }

  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _taps.close();
  }
}
