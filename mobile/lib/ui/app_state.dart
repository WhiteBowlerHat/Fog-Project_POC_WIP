// Settings kept between launches: language and the image formats converted to
// PNG when "non-native images" is on.
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/fog_engine.dart' show convertibleFormats;
import 'strings.dart';

const formatLabels = {'jpg': 'JPG / JPEG', 'tiff': 'TIFF', 'bmp': 'BMP', 'webp': 'WEBP'};

class AppState extends ChangeNotifier {
  final SharedPreferences _prefs;
  String _lang;
  final Map<String, bool> _formats;

  AppState._(this._prefs, this._lang, this._formats);

  static Future<AppState> load() async {
    final prefs = await SharedPreferences.getInstance();
    var lang = prefs.getString('language');
    if (lang == null || !languages.containsKey(lang)) {
      lang = ui.PlatformDispatcher.instance.locale.languageCode == 'fr' ? 'fr' : 'en';
    }
    final formats = {
      for (final f in convertibleFormats.keys) f: prefs.getBool('conversion/$f') ?? true,
    };
    return AppState._(prefs, lang, formats);
  }

  String get language => _lang;
  Strings get t => Strings(_lang);

  set language(String lang) {
    _lang = lang;
    _prefs.setString('language', lang);
    notifyListeners();
  }

  /// Formats converted to PNG (all by default).
  List<String> get conversionFormats => [
        for (final e in _formats.entries)
          if (e.value) e.key,
      ];

  bool formatEnabled(String f) => _formats[f] ?? false;

  void setFormat(String f, bool on) {
    _formats[f] = on;
    _prefs.setBool('conversion/$f', on);
    notifyListeners();
  }
}
