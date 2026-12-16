// Fog Project, mobile version (Android / iOS).
//
// The engine (lib/engine) is a bit-for-bit port of the Python engine of the PC
// version (fog/fastfog.py): images made on a PC can be read on the phone and
// the other way round (see test/engine_test.dart).
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'ui/app_state.dart';
import 'ui/home.dart';
import 'ui/output.dart';
import 'ui/theme.dart';
import 'version.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: FogColors.background,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  await loadVersion();
  final state = await AppState.load();
  cleanTemporaryShares(); // results shared during a previous session
  runApp(FogApp(state: state));
}

class FogApp extends StatelessWidget {
  final AppState state;
  const FogApp({super.key, required this.state});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Fog',
        debugShowCheckedModeBanner: false,
        theme: fogTheme(),
        home: Home(state: state),
      );
}
