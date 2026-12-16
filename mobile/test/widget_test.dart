// The interface starts on the home screen, opens Eole & Achlys, switches between Encrypt and Decrypt, checks the
// fields before running, and changes language.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fog_mobile/main.dart';
import 'package:fog_mobile/ui/app_state.dart';
import 'package:fog_mobile/version.dart';

void main() {
  testWidgets('Encrypt / Decrypt panels, checks and language', (tester) async {
    // a Pixel 7 screen: 1080 x 2400 pixels at 2.625 -> about 412 x 915
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'language': 'fr'});
    PackageInfo.setMockInitialValues(
        appName: 'Fog', packageName: 'fog', version: '9.8.7', buildNumber: '1', buildSignature: '');
    await loadVersion();
    final state = await AppState.load();
    await tester.pumpWidget(FogApp(state: state));
    await tester.pumpAndSettle();

    // home screen: two buttons
    expect(find.text('Eole & Achlys'), findsOneWidget);
    expect(find.text('Hermes'), findsOneWidget);
    expect(find.text('Version M_9.8.7'), findsOneWidget); // the installed version
    await tester.tap(find.byKey(const Key('menu_crypto')));
    await tester.pumpAndSettle();

    // encryption panel first
    expect(find.text('Confirmation de la clé'), findsOneWidget);
    expect(find.text("Ajout d'images non-natives"), findsOneWidget);

    // Encrypt with an empty key -> warning
    await tester.tap(find.byKey(const Key('encrypt_button')));
    await tester.pumpAndSettle();
    expect(find.text('Veuillez saisir une clé.'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // keys that differ -> warning
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'abc');
    await tester.enterText(fields.at(1), 'abd');
    await tester.tap(find.byKey(const Key('encrypt_button')));
    await tester.pumpAndSettle();
    expect(find.text('Les deux clés ne correspondent pas.'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // decryption panel
    await tester.tap(find.text('Déchiffrer').first);
    await tester.pumpAndSettle();
    expect(find.text('facultative (lue dans les images si vide)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('decrypt_button')));
    await tester.pumpAndSettle();
    expect(find.text('Veuillez saisir une clé.'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // language -> English
    state.language = 'en';
    await tester.pumpAndSettle();
    expect(find.text('Encrypt'), findsWidgets);
    expect(find.text('optional (read from the images if empty)'), findsOneWidget);
  });
}
