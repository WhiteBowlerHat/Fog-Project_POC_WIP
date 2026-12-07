// Screenshots of the interface at the size of a Pixel 7, with the real fonts.
// Not part of the normal tests: run with
//   flutter test test/screenshots_test.dart --update-goldens --tags screenshots
// The pictures are written to test/screenshots/.
@Tags(['screenshots'])
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fog_mobile/main.dart';
import 'package:fog_mobile/ui/app_state.dart';

Future<void> _loadFonts() async {
  final dir = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      final bytes = File('$dir/$f').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  await load('Roboto', ['roboto-regular.ttf', 'roboto-medium.ttf', 'roboto-bold.ttf', 'roboto-italic.ttf']);
  await load('MaterialIcons', ['materialicons-regular.otf']);
}

void main() {
  setUpAll(_loadFonts);

  Future<void> shot(WidgetTester tester, String lang, String name, Future<void> Function() action) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'language': lang});
    final state = await AppState.load();
    await tester.pumpWidget(FogApp(state: state));
    await tester.pumpAndSettle();
    // images load asynchronously: wait for the logo before taking the picture
    final ctx = tester.element(find.byType(Scaffold));
    await tester.runAsync(() => precacheImage(const AssetImage('assets/logo.png'), ctx));
    await tester.pumpAndSettle();
    await action();
    await tester.pumpAndSettle();
    await expectLater(find.byType(FogApp), matchesGoldenFile('screenshots/$name.png'));
  }

  testWidgets('encrypt', (t) => shot(t, 'fr', 'encrypt_fr', () async {
        await t.enterText(find.byType(TextField).at(0), 'secret');
        await t.tap(find.byType(TextField).at(0));
      }));
  testWidgets('decrypt', (t) => shot(t, 'fr', 'decrypt_fr', () async {
        await t.tap(find.text('Déchiffrer').first);
      }));
  testWidgets('settings', (t) => shot(t, 'fr', 'settings_fr', () async {
        await t.tap(find.byIcon(Icons.settings));
      }));
  testWidgets('help en', (t) => shot(t, 'en', 'help_en', () async {
        await t.tap(find.byIcon(Icons.help_outline));
      }));
}
