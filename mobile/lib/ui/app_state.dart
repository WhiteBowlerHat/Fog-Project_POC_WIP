// Settings kept between launches: language, the image formats converted to
// PNG when "non-native images" is on, and how far back Hermes decrypts.
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/fog_engine.dart' show convertibleFormats;
import 'strings.dart';

const formatLabels = {'jpg': 'JPG / JPEG', 'tiff': 'TIFF', 'bmp': 'BMP', 'webp': 'WEBP'};

/// How far back Hermes looks for secrets by itself, in hours: from the last
/// hour to one week. Older images are only read when asked.
const decryptWindows = [1, 6, 24, 72, 168];
const defaultDecryptWindow = 24;

class AppState extends ChangeNotifier {
  final SharedPreferences _prefs;
  String _lang;
  final Map<String, bool> _formats;
  int _windowHours;
  bool _showDeleted;
  bool _notifications;

  AppState._(this._prefs, this._lang, this._formats, this._windowHours, this._showDeleted, this._notifications);

  static Future<AppState> load() async {
    final prefs = await SharedPreferences.getInstance();
    var lang = prefs.getString('language');
    if (lang == null || !languages.containsKey(lang)) {
      lang = ui.PlatformDispatcher.instance.locale.languageCode == 'fr' ? 'fr' : 'en';
    }
    final formats = {
      for (final f in convertibleFormats.keys) f: prefs.getBool('conversion/$f') ?? true,
    };
    var window = prefs.getInt('decrypt_window_hours') ?? defaultDecryptWindow;
    if (!decryptWindows.contains(window)) window = defaultDecryptWindow;
    return AppState._(prefs, lang, formats, window, prefs.getBool('show_deleted_chats') ?? false,
        prefs.getBool('notifications') ?? true);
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

  /// Hermes decrypts by itself the secrets of this period (hours).
  int get decryptWindowHours => _windowHours;
  Duration get decryptWindow => Duration(hours: _windowHours);

  set decryptWindowHours(int hours) {
    _windowHours = hours.clamp(decryptWindows.first, decryptWindows.last);
    _prefs.setInt('decrypt_window_hours', _windowHours);
    notifyListeners();
  }

  /// Hermes also lists the chats with deleted accounts (off by default).
  bool get showDeletedChats => _showDeleted;

  set showDeletedChats(bool on) {
    _showDeleted = on;
    _prefs.setBool('show_deleted_chats', on);
    notifyListeners();
  }

  /// A notification when a message arrives (on by default).
  bool get notifications => _notifications;

  set notifications(bool on) {
    _notifications = on;
    _prefs.setBool('notifications', on);
    notifyListeners();
  }

  /// Hermes shows the mail side (otherwise Telegram): the last one used.
  bool get hermesMail => _prefs.getString('hermes_service') == 'mail';

  set hermesMail(bool on) {
    _prefs.setString('hermes_service', on ? 'mail' : 'telegram');
    notifyListeners();
  }

  /// Is this message recent enough to be decrypted by itself?
  bool inDecryptWindow(DateTime date) => DateTime.now().difference(date) <= decryptWindow;
}
