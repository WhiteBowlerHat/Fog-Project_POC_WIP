// Runs on a real iPhone simulator (GitHub Actions, see .github/workflows/ios.yml):
// goes through the main screens and takes a screenshot of each, and checks on
// the device what the PC tests cannot (engine in an isolate, TDLib, keychain,
// the native "fog/secure" channel, the camera permission plugin).
//
//   flutter drive --driver=test_driver/integration_test.dart \
//     --target=integration_test/screens_test.dart -d <simulator>
// Pictures: build/ios_screenshots/.
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fog_mobile/engine/fog_engine.dart';
import 'package:fog_mobile/main.dart';
import 'package:fog_mobile/version.dart';
import 'package:fog_mobile/messaging/chat_service.dart';
import 'package:fog_mobile/telegram/key_page.dart';
import 'package:fog_mobile/ui/app_state.dart';
import 'package:fog_mobile/ui/theme.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  var shots = 0;

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    shots++;
    await binding.takeScreenshot('${shots.toString().padLeft(2, '0')}_$name');
  }

  /// Pumps until [found] is true or [seconds] have passed (real time).
  Future<void> waitFor(WidgetTester tester, bool Function() found, {int seconds = 30}) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while (!found() && DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  Future<AppState> frenchState() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setString('language', 'fr');
    return AppState.load();
  }

  testWidgets('engine on the device: hide then recover in an isolate', (tester) async {
    final secret = Uint8List.fromList(List.generate(3000, (i) => (i * 7) & 0xff));
    final back = await Isolate.run(() {
      final covers = [
        for (var n = 0; n < 2; n++)
          InputImage('cover$n.png', img.encodePng(img.Image(width: 320, height: 240)..clear(img.ColorRgb8(40 + n * 60, 90, 140)))),
      ];
      final hidden = hide(key: 'iphone test', fileName: 'secret.bin', data: secret, images: covers);
      return recover(key: 'iphone test', images: [for (final o in hidden.images) InputImage(o.name, o.png)]);
    });
    expect(back.fileName, 'secret.bin');
    expect(back.data, secret);
  });

  testWidgets('screens: home, Eole & Achlys, settings, Hermes', (tester) async {
    await loadVersion();
    final state = await frenchState();
    await tester.pumpWidget(FogApp(state: state));
    await tester.pumpAndSettle();
    await shot(tester, 'home');

    await tester.tap(find.byKey(const Key('menu_crypto')));
    await shot(tester, 'encrypt');
    await tester.tap(find.text('Déchiffrer').first);
    await shot(tester, 'decrypt');
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.settings));
    await shot(tester, 'settings');
    Navigator.of(tester.element(find.byType(BottomSheet))).pop();
    await tester.pumpAndSettle();

    // Hermes starts the real TDLib: it must reach a login (or set-up) screen
    await tester.tap(find.byKey(const Key('menu_hermes')));
    await tester.pump();
    await waitFor(tester, () => find.byType(TextField).evaluate().isNotEmpty, seconds: 45);
    await shot(tester, 'hermes');
    expect(find.byType(TextField), findsWidgets, reason: 'TDLib did not reach the login screen');
  });

  testWidgets('keys: QR code, scan screen, password (secure screen channel)', (tester) async {
    final state = await frenchState();
    await const FlutterSecureStorage().deleteAll(); // real keychain
    const chat = ChatEntry(1, 'Alice', true);
    await tester.pumpWidget(MaterialApp(
      theme: fogTheme(),
      debugShowCheckedModeBanner: false,
      home: KeyPage(state: state, chat: chat),
    ));
    await waitFor(tester, () => find.byKey(const Key('create_qr')).evaluate().isNotEmpty);
    await shot(tester, 'key_choice');

    await tester.tap(find.byKey(const Key('create_qr')));
    await waitFor(tester, () => find.byKey(const Key('key_qr')).evaluate().isNotEmpty);
    await shot(tester, 'key_qr');
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('scan_qr')));
    await tester.pump(const Duration(seconds: 2)); // permission status from permission_handler
    await shot(tester, 'key_scan');
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('password_mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('generate_password')));
    await shot(tester, 'key_password');

    final save = find.byKey(const Key('save_password'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await waitFor(tester, () => find.byKey(const Key('show_key_again')).evaluate().isNotEmpty);
    await shot(tester, 'key_saved');
    expect(await const FlutterSecureStorage().read(key: 'chat_key_1'), isNotNull,
        reason: 'the key was not written to the keychain');
  });
}
