// Notifications of the Telegram messages received, shown by the phone itself
// (no push server: Fog has none). They work while the app runs, in the
// foreground or in the background, until the system stops it.
//
// A notification only names the chat, never the content of the message
// (secrets stay in the app). One notification per chat, with the count.
import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../ui/app_state.dart';
import '../ui/strings.dart';
import 'secret_detector.dart';
import 'telegram_service.dart';

class MessageNotifier {
  final AppState state;
  final TelegramService tg;
  final SecretDetector secrets;
  final _plugin = FlutterLocalNotificationsPlugin();
  final _taps = StreamController<int>.broadcast();
  final Map<int, int> _counts = {}; // chat id -> messages not seen yet
  StreamSubscription<TgMessage>? _sub;
  bool _ready = false;

  MessageNotifier(this.state, this.tg, this.secrets);

  /// Chat ids of the notifications the user tapped.
  Stream<int> get taps => _taps.stream;

  /// Prepares the notifications; returns the chat of the notification that
  /// launched the app, if any.
  Future<int?> init() async {
    if (!Platform.isAndroid && !Platform.isIOS) return null;
    try {
      await _plugin.initialize(
        settings: notificationSettings,
        onDidReceiveNotificationResponse: (r) {
          final id = int.tryParse(r.payload ?? '');
          if (id != null) _taps.add(id);
        },
      );
      _ready = true;
      _sub = tg.newMessages.listen(_onMessage);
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

  Future<void> _onMessage(TgMessage m) async {
    if (m.outgoing || m.pending || !state.notifications) return;
    // history synchronized after a reconnection: not new for the user
    if (DateTime.now().difference(m.date) > const Duration(minutes: 5)) return;
    if (_foreground && secrets.openChat == m.chatId) return; // already on screen
    TgChatInfo info;
    try {
      info = await tg.chatInfo(m.chatId);
    } on TgError {
      return;
    }
    if (info.muted || info.channel) return;
    final n = _counts[m.chatId] = (_counts[m.chatId] ?? 0) + 1;
    await showChatNotification(_plugin, state.t, m.chatId, info.title, n);
  }

  /// The chat was opened: its notification goes away.
  Future<void> clear(int chatId) async {
    _counts.remove(chatId);
    if (!_ready) return;
    try {
      // also those shown by the push handler while the app was closed
      await _plugin.cancel(id: notificationIdFor(chatId));
    } catch (_) {
      // already gone
    }
  }

  void dispose() {
    _sub?.cancel();
    _taps.close();
  }
}

const notificationSettings = InitializationSettings(
  android: AndroidInitializationSettings('@drawable/ic_stat_fog'),
  // asked later, once signed in to Telegram (not at the first launch)
  iOS: DarwinInitializationSettings(
      requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
);

int notificationIdFor(int chatId) => chatId.hashCode & 0x7fffffff;

/// The notification of a chat: its name and how many messages are new, never
/// their content. Also used by the push handler (push.dart).
Future<void> showChatNotification(
    FlutterLocalNotificationsPlugin plugin, Strings t, int chatId, String title, int n) async {
  try {
    await plugin.show(
      id: notificationIdFor(chatId),
      title: title,
      body: n <= 1 ? t('notif_one') : t('notif_many', {'n': n}),
      payload: '$chatId',
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'hermes_messages',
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
