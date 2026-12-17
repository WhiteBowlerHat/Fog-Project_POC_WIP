// "Sign in with Google": Google's own screen (Google Play services) asks the
// user to let Fog use their Gmail mailbox. Fog never sees a password; it gets
// access tokens, valid for an hour, that only Google's servers accept.
//
// Android only for now. The app is recognized by its package name and its
// signature (an "Android" OAuth client in Google Cloud): no identifier here.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in_android/google_sign_in_android.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import '../messaging/chat_service.dart';
import 'mail_format.dart';

class GoogleAuth {
  /// Reading and sending by IMAP / SMTP: Google has no narrower permission.
  static const mailScope = 'https://mail.google.com/';
  static const _scopes = [mailScope, 'https://www.googleapis.com/auth/userinfo.email'];

  final GoogleSignInPlatform? _forTests;
  GoogleAuth([this._forTests]);

  bool get available => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  late final GoogleSignInPlatform _google = _forTests ?? GoogleSignInAndroid();
  Future<void>? _ready;

  Future<String?> _ask(String? address, {required bool prompt}) async {
    try {
      await (_ready ??= _google.init(const InitParameters()));
      final r = await _google.clientAuthorizationTokensForScopes(ClientAuthorizationTokensForScopesParameters(
        request:
            AuthorizationRequestDetails(scopes: _scopes, userId: null, email: address, promptIfUnauthorized: prompt),
      ));
      return r?.accessToken;
    } on GoogleSignInException catch (e) {
      throw _error(e);
    } catch (e) {
      _ready = null;
      throw ServiceError('${e.runtimeType}', key: 'mail_google_error', args: {'error': '${e.runtimeType}'});
    }
  }

  static ServiceError _error(GoogleSignInException e) {
    final text = e.description ?? e.code.name;
    // Google Play services put a number first: "16: ..."
    final number = RegExp(r'(?:^|: )(\d{1,5}):').firstMatch(text)?.group(1);
    if (e.code == GoogleSignInExceptionCode.canceled || number == '16' || number == '12501') {
      return ServiceError(text, key: 'mail_google_cancelled');
    }
    if (number == '7') return ServiceError(text, key: 'mail_no_network');
    return ServiceError(text, key: 'mail_google_error', args: {'error': text});
  }

  /// Shows Google's screen; returns the address of the account chosen, or
  /// null if the user gave nothing. `address`: the one expected, if known.
  Future<String?> choose([String? address]) async {
    final token = await _ask(address, prompt: true);
    return token == null ? null : _addressOf(token);
  }

  /// A token for the mailbox, without showing anything; null when Google
  /// wants the user to sign in again.
  Future<String?> token(String address) => _ask(address, prompt: false);

  /// Google refused this token: the next one will be new.
  Future<void> drop(String token) async {
    try {
      await _google.clearAuthorizationToken(ClearAuthorizationTokenParams(accessToken: token));
    } catch (e) {
      debugPrint('token not dropped: ${e.runtimeType}');
    }
  }

  /// Takes back the access given to Fog (best effort).
  Future<void> forget(String address) async {
    try {
      // the module only takes back the access of the accounts it has just used
      await token(address);
      await _google.disconnect(const DisconnectParams());
    } catch (e) {
      debugPrint('access not taken back: ${e.runtimeType}');
    }
  }

  static Future<String> _addressOf(String token) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final r = await client.getUrl(Uri.https('www.googleapis.com', '/oauth2/v3/userinfo')).then((q) {
        q.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        return q.close();
      }).timeout(const Duration(seconds: 20));
      final body = await r.transform(utf8.decoder).join().timeout(const Duration(seconds: 20));
      final json = r.statusCode == 200 ? jsonDecode(body) : null;
      final address = json is Map && json['email'] is String ? normalAddress(json['email'] as String) : null;
      if (address != null) return address;
      throw ServiceError('userinfo ${r.statusCode}',
          key: 'mail_google_error', args: {'error': 'userinfo ${r.statusCode}'});
    } on ServiceError {
      rethrow;
    } on FormatException {
      throw const ServiceError('userinfo', key: 'mail_google_error', args: {'error': 'userinfo'});
    } catch (e) {
      throw ServiceError('$e', key: 'mail_no_network');
    } finally {
      client.close(force: true);
    }
  }
}
