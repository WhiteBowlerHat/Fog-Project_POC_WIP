// "Sign in with Google": what Fog asks Google's module, and what it says of
// its errors (the module itself only works on a phone).
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import 'package:fog_mobile/mail/google_auth.dart';
import 'package:fog_mobile/messaging/chat_service.dart';

class _Module extends GoogleSignInPlatform {
  AuthorizationRequestDetails? asked;
  GoogleSignInException? fail;
  String? token;
  final cleared = <String>[];
  @override
  Future<void> init(InitParameters params) async {}
  @override
  Future<ClientAuthorizationTokenData?> clientAuthorizationTokensForScopes(
      ClientAuthorizationTokensForScopesParameters params) async {
    asked = params.request;
    if (fail != null) throw fail!;
    return token == null ? null : ClientAuthorizationTokenData(accessToken: token!);
  }

  @override
  Future<void> clearAuthorizationToken(ClearAuthorizationTokenParams params) async => cleared.add(params.accessToken);

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  test('tokens are asked without showing anything', () async {
    final m = _Module()..token = 'abc';
    final g = GoogleAuth(m);
    expect(await g.token('me@gmail.com'), 'abc');
    expect(m.asked!.promptIfUnauthorized, isFalse);
    expect(m.asked!.email, 'me@gmail.com');
    expect(m.asked!.scopes, contains(GoogleAuth.mailScope));
    await g.drop('abc');
    expect(m.cleared, ['abc']);
    m.token = null;
    expect(await g.token('me@gmail.com'), isNull);
    expect(await g.choose(), isNull);
    expect(m.asked!.promptIfUnauthorized, isTrue);
    expect(m.asked!.email, isNull);
  });

  test('errors', () async {
    Future<String?> key(String text, [GoogleSignInExceptionCode code = GoogleSignInExceptionCode.unknownError]) async {
      final g = GoogleAuth(_Module()..fail = GoogleSignInException(code: code, description: text));
      try {
        await g.choose();
      } on ServiceError catch (e) {
        return e.key;
      }
      return 'none';
    }

    expect(await key('', GoogleSignInExceptionCode.canceled), 'mail_google_cancelled');
    expect(await key('SDK reported an exception: 16: cancelled'), 'mail_google_cancelled');
    expect(await key('Authorization failed: 7: '), 'mail_no_network');
    expect(await key('Authorization failed: 10: '), 'mail_google_error');
    expect(await key('Authorization failed: [28444] Developer console is not set up correctly.'), 'mail_google_error');
  });
}
