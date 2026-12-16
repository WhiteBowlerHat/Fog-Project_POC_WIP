// Push notifications (Android): like the official apps, Telegram's servers
// send a push through Google (Firebase Cloud Messaging) when a message
// arrives, even when Fog is closed. No server of our own: Telegram sends the
// pushes with the Firebase credentials entered on my.telegram.org (Push
// credentials > FCM service account).
//
// Pushes are encrypted end to end (only TDLib can read them) and say nothing
// readable to Google. The notification shown only names the chat.
//
// Without Firebase configuration (android/app/google-services.json missing),
// all this is off and notifications only come while the app runs.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tdlib/td_runtime.dart' as td;

import '../ui/app_state.dart';
import 'notifier.dart';
import 'td_shared.dart';
import 'telegram_service.dart';

/// Main isolate: Firebase, and registering this phone with Telegram.
class PushSetup {
  final TelegramService tg;
  static const _renewedKey = 'push_token_renewed';
  bool _registered = false;
  bool _renewing = false;
  StreamSubscription<String>? _tokenSub;
  StreamSubscription<RemoteMessage>? _messageSub;

  PushSetup(this.tg);

  Future<void> init() async {
    if (!Platform.isAndroid) return; // iOS: Telegram offers no Apple push for third-party apps here
    try {
      await Firebase.initializeApp(); // from google-services.json
    } catch (e) {
      debugPrint('push notifications off (no Firebase configuration): $e');
      return;
    }
    FirebaseMessaging.onBackgroundMessage(fogPushBackground);
    // app in the foreground: its own TDLib handles the push
    _messageSub = FirebaseMessaging.onMessage.listen((m) => tg.processPush(pushPayload(m)));
    // Telegram sends to a classic FCM registration token: the newer
    // installation-id API (register / onRegistered) is not what it expects
    // ignore: deprecated_member_use
    _tokenSub = FirebaseMessaging.instance.onTokenRefresh.listen((token) {
      if (!_renewing) _register(token); // otherwise registered by _onTelegram
    });
    tg.addListener(_onTelegram);
    _onTelegram();
  }

  Future<void> _onTelegram() async {
    if (tg.state != TgState.ready) {
      _registered = false; // signed out: register again at the next sign-in
      return;
    }
    if (_registered) return;
    _registered = true;
    try {
      // Once: a new token. Google may no longer know the one kept on the phone
      // (404 on every push), while TDLib, which already registered it, would
      // never send it to Telegram again.
      final prefs = await SharedPreferences.getInstance();
      final renew = !(prefs.getBool(_renewedKey) ?? false);
      if (renew) {
        _renewing = true;
        // ignore: deprecated_member_use
        await FirebaseMessaging.instance.deleteToken();
        debugPrint('push token: old one deleted');
      }
      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken();
      debugPrint('push token: ${token == null ? 'none' : 'received'}'); // never the token itself
      if (token != null && await _register(token) && renew) await prefs.setBool(_renewedKey, true);
    } catch (e) {
      debugPrint('push token: $e');
    } finally {
      _renewing = false;
    }
  }

  /// True once Telegram has accepted the token.
  Future<bool> _register(String token) async {
    if (tg.state != TgState.ready) return false;
    final time = Stopwatch()..start();
    try {
      await tg.registerPush(token).timeout(const Duration(seconds: 30));
      // a few ms: TDLib had already registered this token, the server was not asked
      debugPrint('push registration: accepted by Telegram (${time.elapsedMilliseconds} ms)');
      return true;
    } on TimeoutException {
      debugPrint('push registration: no answer from Telegram after 30 s');
    } on TgError catch (e) {
      debugPrint('push registration: $e');
    }
    return false;
  }

  void dispose() {
    tg.removeListener(_onTelegram);
    _tokenSub?.cancel();
    _messageSub?.cancel();
  }
}

/// The push as TDLib wants it: the fields sent by Telegram, plus the time
/// Google received it.
String pushPayload(RemoteMessage m) => jsonEncode({
      ...m.data,
      if (m.sentTime != null) 'google.sent_time': m.sentTime!.millisecondsSinceEpoch,
      if (m.notification?.android?.sound != null) 'google.notification.sound': m.notification!.android!.sound,
    });

/// A push while the app is closed or in the background, in an isolate of its
/// own. If the app runs, its TDLib takes the push (and notifies as usual).
/// Otherwise TDLib is started here for a few seconds: it decrypts the push,
/// says which chats have new messages, and the notifications are shown.
@pragma('vm:entry-point')
Future<void> fogPushBackground(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  debugPrint('push: received in the background');
  final payload = pushPayload(message);
  if (await TdShared.handToMain(payload)) {
    debugPrint('push: handed to the running app');
    return;
  }

  final state = await AppState.load();
  if (!state.notifications || !await TelegramService.hadSession()) return;
  final api = await TdShared.apiCredentials();
  if (api == null) return;

  final busy = ReceivePort();
  if (!IsolateNameServer.registerPortWithName(busy.sendPort, TdShared.pushPortName)) {
    busy.close(); // another push is being handled: it will see the news too
    return;
  }
  td.TdRuntime? runtime;
  try {
    runtime = await TdShared.startRuntime();
    final client = runtime.createClient();
    await TdShared.rememberClient(client.id);

    final counts = <int, int>{}; // chat id -> messages to notify
    final groups = client.on<td.UpdateNotificationGroup>().listen((u) {
      if (u.addedNotifications.isNotEmpty) counts[u.chatId] = u.totalCount;
    });
    final parameters = await TdShared.parameters(api.$1, api.$2);
    final opened = Completer<bool>(); // database open (signed in or not)
    final auth = client.authorizationStates.listen((s) async {
      switch (s) {
        case td.AuthorizationStateWaitTdlibParameters():
          try {
            await client.invoke(parameters);
          } catch (_) {
            if (!opened.isCompleted) opened.complete(false);
          }
        case td.AuthorizationStateReady():
          if (!opened.isCompleted) opened.complete(true);
        case td.AuthorizationStateWaitPhoneNumber() || td.AuthorizationStateClosed():
          if (!opened.isCompleted) opened.complete(false);
        default:
      }
    });
    try {
      if (!await opened.future.timeout(const Duration(seconds: 20))) return;
      // TDLib's notification API: says which chats to notify (and follows
      // the chats muted in Telegram)
      await client.invoke(const td.SetOption(name: 'notification_group_count_max', value: td.OptionValueInteger(value: 5)));
      var wait = const Duration(milliseconds: 1500);
      try {
        await client.invoke(td.ProcessPushNotification(payload: payload));
      } on td.TdException catch (e) {
        // 406: TDLib must ask the server; give it time
        wait = e.error.code == 406 ? const Duration(seconds: 8) : wait;
      }
      final end = DateTime.now().add(wait);
      while (DateTime.now().isBefore(end) && (counts.isEmpty || wait.inSeconds > 2)) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        if (counts.isNotEmpty && wait.inSeconds > 2) break;
      }
      debugPrint('push: ${counts.length} chat(s) to notify');
      if (counts.isEmpty) return;

      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(settings: notificationSettings);
      for (final e in counts.entries) {
        try {
          final c = await client.invoke(td.GetChat(chatId: e.key));
          final type = c.type;
          if (type is td.ChatTypeSupergroup && type.isChannel) continue; // as in the app
          await showChatNotification(plugin, state.t, e.key, c.title, e.value);
        } on td.TdException {
          // unknown chat
        }
      }
    } finally {
      await groups.cancel();
      await auth.cancel();
    }
  } catch (e) {
    debugPrint('push: $e');
  } finally {
    if (runtime != null) {
      final ids = runtime.liveClientIds;
      try {
        await runtime.close(timeout: const Duration(seconds: 10));
      } catch (_) {
        // closed anyway with the process
      }
      for (final id in ids) {
        await TdShared.forgetClient(id);
      }
    }
    IsolateNameServer.removePortNameMapping(TdShared.pushPortName);
    busy.close();
  }
}
