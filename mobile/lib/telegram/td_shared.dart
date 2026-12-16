// What the app (main isolate) and the push handler (its own isolate, started
// by Firebase when a push arrives, the app open or not) share to run TDLib.
//
// TDLib allows one receiver per process: only one isolate at a time may run
// it. The app announces its TDLib under [mainPortName]: a push received while
// it runs is handed to it. Otherwise the push handler runs TDLib itself for a
// few seconds, announced under [pushPortName]; the app waits for it to finish
// before starting its own.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:ui';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tdlib/td_runtime.dart' as td;

import '../version.dart';
import 'api_credentials.dart';

class TdShared {
  static const _secure = FlutterSecureStorage();

  static const mainPortName = 'fog.tdlib.main';
  static const pushPortName = 'fog.tdlib.push';
  static const _clientsKey = 'tdlib_clients'; // "<process id>:<client ids>"

  /// The Telegram API identifiers: built into the app, otherwise entered once
  /// (developer builds). Null when there are none.
  static Future<(int, String)?> apiCredentials() async {
    if (hasEmbeddedApi) return (embeddedApiId, embeddedApiHash);
    final id = await _secure.read(key: 'tg_api_id');
    final hash = await _secure.read(key: 'tg_api_hash');
    if (id == null || hash == null) return null;
    return (int.parse(id), hash);
  }

  static Future<String> _databaseKey() async {
    var k = await _secure.read(key: 'tg_db_key');
    if (k == null) {
      final r = Random.secure();
      k = base64.encode(List<int>.generate(32, (_) => r.nextInt(256)));
      await _secure.write(key: 'tg_db_key', value: k);
    }
    return k;
  }

  static Future<td.SetTdlibParameters> parameters(int apiId, String apiHash) async {
    if (appVersion == 'M') await loadVersion(); // push handler: an isolate of its own
    final dir = (await getApplicationSupportDirectory()).path;
    return td.SetTdlibParameters(
      useTestDc: false,
      databaseDirectory: '$dir/tdlib',
      filesDirectory: '$dir/tdlib_files',
      databaseEncryptionKey: await _databaseKey(),
      useFileDatabase: true,
      useChatInfoDatabase: true,
      useMessageDatabase: true,
      useSecretChats: false,
      apiId: apiId,
      apiHash: apiHash,
      systemLanguageCode: PlatformDispatcher.instance.locale.languageCode,
      deviceModel: 'Fog (${Platform.operatingSystem})',
      systemVersion: Platform.operatingSystemVersion,
      applicationVersion: appVersion,
    );
  }

  /// Starts this isolate's TDLib runtime. First closes the clients left in
  /// this process by an isolate that is gone (a closed screen, a finished
  /// push handler): they still hold the database.
  static Future<td.TdRuntime> startRuntime() async {
    final running = td.TdRuntime.instance;
    if (running != null) return running;
    final stale = await _leftClients();
    final runtime = await td.TdRuntime.start(logVerbosityLevel: 1, staleClientIds: stale);
    if (stale.isNotEmpty) {
      await _saveClients(const []);
      await Future<void>.delayed(const Duration(seconds: 2)); // let them close
    }
    return runtime;
  }

  static Future<List<int>> _leftClients() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload(); // written by another isolate
    final v = prefs.getString(_clientsKey) ?? '';
    final parts = v.split(':');
    if (parts.length != 2 || parts[0] != '$pid') return const []; // other process: gone with it
    return [for (final s in parts[1].split(',')) ?int.tryParse(s)];
  }

  static Future<void> _saveClients(List<int> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_clientsKey, '$pid:${ids.join(',')}');
  }

  /// A client of this process, to close if its isolate disappears.
  static Future<void> rememberClient(int id) async => _saveClients({...await _leftClients(), id}.toList());

  static Future<void> forgetClient(int id) async =>
      _saveClients((await _leftClients()).where((c) => c != id).toList());

  /// Is the TDLib of the other isolate running? (asked by the app before
  /// starting its own: waits for the push handler to finish, 40 s at most)
  static Future<void> waitForPushHandler() async {
    for (var i = 0; i < 80 && IsolateNameServer.lookupPortByName(pushPortName) != null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    IsolateNameServer.removePortNameMapping(pushPortName); // a handler that died
  }

  /// Announces the app's TDLib; `onPush` receives the pushes handed over.
  static ReceivePort serveMain(Future<void> Function(String payload) onPush) {
    final port = ReceivePort();
    IsolateNameServer.removePortNameMapping(mainPortName);
    IsolateNameServer.registerPortWithName(port.sendPort, mainPortName);
    port.listen((m) async {
      if (m is List && m.length == 2 && m[0] is String && m[1] is SendPort) {
        (m[1] as SendPort).send(true); // "I am alive, I take it"
        await onPush(m[0] as String);
      }
    });
    return port;
  }

  /// Hands a push to the app's TDLib; false if the app is not running.
  static Future<bool> handToMain(String payload) async {
    final main = IsolateNameServer.lookupPortByName(mainPortName);
    if (main == null) return false;
    final reply = ReceivePort();
    try {
      main.send([payload, reply.sendPort]);
      await reply.first.timeout(const Duration(seconds: 3));
      return true;
    } on TimeoutException {
      IsolateNameServer.removePortNameMapping(mainPortName); // its isolate is gone
      return false;
    } finally {
      reply.close();
    }
  }
}
