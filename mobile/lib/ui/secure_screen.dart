// Screens that show a key (QR code, password):
// * Android: no screenshot, no screen recording, and a blank thumbnail in the
//   recent apps (FLAG_SECURE);
// * iOS (screenshots cannot be blocked): the screen is covered in the app
//   switcher and while it is recorded or mirrored (see AppDelegate.swift).
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

class SecureScreen {
  static const _channel = MethodChannel('fog/secure');
  static int _users = 0; // nested screens

  static Future<void> enter() async {
    if (_users++ == 0) await _set(true);
  }

  static Future<void> leave() async {
    if (_users > 0 && --_users == 0) await _set(false);
  }

  static Future<void> _set(bool on) async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    try {
      await _channel.invokeMethod<void>('setSecure', {'on': on});
    } on MissingPluginException {
      // tests
    } on PlatformException {
      // not important enough to stop
    }
  }
}

/// Copies a secret, then empties the clipboard after a minute if it still
/// holds it.
Future<void> copySecret(String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  Timer(const Duration(seconds: 60), () async {
    final now = await Clipboard.getData(Clipboard.kTextPlain);
    if (now?.text == text) await Clipboard.setData(const ClipboardData(text: ''));
  });
}
