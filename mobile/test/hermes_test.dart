// Hermes: choosing between Telegram and Mail, signing in to a mailbox, a
// conversation by email (notice, sender warnings, sending), and the images
// made smaller before hiding.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fog_mobile/engine/fog_engine.dart';
import 'package:fog_mobile/mail/google_auth.dart';
import 'package:fog_mobile/mail/mail_format.dart';
import 'package:fog_mobile/mail/mail_service.dart';
import 'package:fog_mobile/messaging/chat_service.dart';
import 'package:fog_mobile/telegram/conversation_page.dart';
import 'package:fog_mobile/telegram/secret_detector.dart';
import 'package:fog_mobile/telegram/telegram_service.dart';
import 'package:fog_mobile/ui/app_state.dart';
import 'package:fog_mobile/ui/covers.dart';
import 'package:fog_mobile/ui/home.dart';
import 'package:fog_mobile/ui/theme.dart';

/// Telegram without TDLib.
class _NoTelegram extends TelegramService {
  int started = 0;
  @override
  Future<void> ensureStarted() async => started++;
}

/// Google without Google: the account the user would choose.
class FakeGoogle extends GoogleAuth {
  String? account;
  String? asked;
  ServiceError? fail;
  @override
  Future<String?> choose([String? address]) async {
    asked = address;
    if (fail != null) throw fail!;
    return address ?? account;
  }

  @override
  Future<void> forget(String address) async {}
}

/// A mailbox without network.
class FakeMailbox extends MailService {
  final List<ChatMessage> messages;
  final _new = StreamController<ChatMessage>.broadcast(sync: true);
  MailAccount? tried;
  ServiceError? refuse;
  bool lost = false;
  FakeMailbox(this.messages, {MailState start = MailState.signedOut, FakeGoogle? google})
      : super(google: google ?? FakeGoogle()) {
    state = start;
  }

  @override
  bool get googleLost => lost;
  @override
  Future<void> refresh({bool insist = false}) async => lost = false;

  static final alice = mailChatId('alice@example.com');

  @override
  Future<void> ensureStarted() async {}
  @override
  Future<void> signIn(MailAccount a) async {
    tried = a;
    if (refuse != null) throw refuse!;
    account = a;
    state = MailState.ready;
    notifyListeners();
  }

  @override
  List<String> get clearNotices => const ['mail_clear_notice'];
  @override
  Stream<ChatMessage> get newMessages => _new.stream;
  @override
  Future<List<ChatEntry>> chats({int limit = 200}) async =>
      [ChatEntry(alice, 'Alice', true, subtitle: 'alice@example.com', last: messages.firstOrNull)];
  @override
  Future<List<ChatMessage>> history(int chatId, {int before = 0, int count = 60}) async =>
      before == 0 ? messages : [];
  @override
  Future<void> markRead(int chatId, List<int> ids) async {}
  @override
  Future<void> sendText(int chatId, String text) async {
    if (refuse != null) throw refuse!;
    _new.add(ChatMessage(
        id: 1 << 40, chatId: chatId, date: DateTime.now(), outgoing: true, kind: ContentKind.text, text: text));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'language': 'en'});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<AppState> screen(WidgetTester tester, Widget Function(AppState) build) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    final state = await AppState.load();
    await tester.pumpWidget(MaterialApp(theme: fogTheme(), home: build(state)));
    await tester.pumpAndSettle();
    return state;
  }

  Finder field(String k) => find.descendant(of: find.byKey(Key(k)), matching: find.byType(TextField));

  testWidgets('choosing Mail, and signing in', (tester) async {
    final telegram = _NoTelegram();
    final google = FakeGoogle();
    final mail = FakeMailbox(const [], google: google);
    final state = await screen(
        tester,
        (s) => HermesScreen(
            state: s,
            telegram: telegram,
            telegramSecrets: SecretDetector(telegram),
            mail: mail,
            mailSecrets: SecretDetector(mail)));
    expect(telegram.started, 1);
    await tester.tap(find.byKey(const Key('hermes_mail')));
    await tester.pumpAndSettle();
    expect(state.hermesMail, isTrue); // shown first the next time
    expect(find.textContaining('not encrypted'), findsOneWidget); // said before signing in

    Future<void> signIn() async {
      await tester.ensureVisible(find.byKey(const Key('mail_sign_in')));
      await tester.tap(find.byKey(const Key('mail_sign_in')));
      await tester.pumpAndSettle();
    }

    await signIn();
    expect(find.text('This email address is not valid.'), findsOneWidget);
    // a provider Fog cannot use: said at once, no password asked
    await tester.enterText(field('mail_address'), 'me@hotmail.com');
    await tester.pumpAndSettle();
    expect(find.textContaining('Microsoft does not let'), findsOneWidget);
    expect(find.byKey(const Key('mail_password')), findsNothing);
    // an unknown one: its servers can be typed
    await tester.enterText(field('mail_address'), 'me@example.org');
    await tester.pumpAndSettle();
    expect(find.text('imap.example.org'), findsOneWidget);
    expect(find.text('smtp.example.org'), findsOneWidget);
    // Yahoo: an app password, with or without its spaces
    await tester.enterText(field('mail_address'), ' Me@Yahoo.com ');
    await tester.pumpAndSettle();
    expect(find.text('App password'), findsOneWidget);
    await tester.enterText(field('mail_password'), 'abcd efgh ijkl mnop');
    mail.refuse = const ServiceError('x', key: 'mail_bad_login');
    await signIn();
    expect(find.text('The provider refused the address or the password.'), findsOneWidget);
    expect(mail.tried!.address, 'me@yahoo.com');
    expect(mail.tried!.google, isFalse);
    expect(mail.tried!.password, 'abcdefghijklmnop');
    expect(mail.tried!.servers.imapHost, 'imap.mail.yahoo.com');
    mail.refuse = null;
    // Gmail: no password, only Google's button, for the address typed
    Future<void> tapGoogle(String k) async {
      await tester.ensureVisible(find.byKey(Key(k)));
      await tester.tap(find.byKey(Key(k)));
      await tester.pumpAndSettle();
    }

    await tester.enterText(field('mail_address'), 'me@gmail.com');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mail_password')), findsNothing);
    expect(find.byKey(const Key('mail_sign_in')), findsNothing);
    google.fail = const ServiceError('x', key: 'mail_google_error', args: {'error': '10: '});
    await tapGoogle('mail_google');
    expect(google.asked, 'me@gmail.com');
    expect(find.textContaining('did not work: 10:'), findsOneWidget);
    // without an address: the user gives up, then chooses an account
    google.fail = null;
    await tester.enterText(field('mail_address'), '');
    await tester.enterText(field('mail_name'), 'Me');
    await tester.pumpAndSettle();
    await tapGoogle('mail_google');
    expect(google.asked, isNull);
    expect(find.text('Sign-in with Google cancelled.'), findsOneWidget);
    google.account = 'me@company.example';
    await tapGoogle('mail_google');
    expect(mail.tried!.address, 'me@company.example');
    expect(mail.tried!.name, 'Me');
    expect(mail.tried!.google, isTrue);
    expect(mail.tried!.password, isEmpty);
    expect(mail.tried!.servers.imapHost, 'imap.gmail.com');
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('alice@example.com'), findsOneWidget);
    expect(find.byKey(const Key('mail_logout')), findsOneWidget);
    // Google wants a new sign-in: a button above the chats, gone afterwards
    expect(find.byKey(const Key('mail_google_reconnect')), findsNothing);
    mail.lost = true;
    mail.notifyListeners();
    await tester.pumpAndSettle();
    await tapGoogle('mail_google_reconnect');
    expect(google.asked, 'me@company.example');
    expect(find.byKey(const Key('mail_google_reconnect')), findsNothing);
    expect(find.text('Alice'), findsOneWidget);
    // back to Telegram: its own side, its own log-out
    await tester.tap(find.byKey(const Key('hermes_telegram')));
    await tester.pumpAndSettle();
    expect(find.text('Alice'), findsNothing);
    expect(find.byKey(const Key('mail_logout')), findsNothing);
  });

  testWidgets('a conversation by email', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'chat_key_${FakeMailbox.alice}': 'k'});
    ChatMessage msg(int id, String text, String? warning) => ChatMessage(
        id: id, chatId: FakeMailbox.alice, date: DateTime.now(), outgoing: false, kind: ContentKind.text, text: text, warning: warning);
    final mail = FakeMailbox([
      msg(3, 'Send me the code', forgedSender),
      msg(2, 'Hi', 'mail_sender_unknown'),
      msg(1, 'Hello', null),
    ], start: MailState.ready);
    await screen(
        tester,
        (s) => ConversationPage(
            state: s,
            service: mail,
            secrets: SecretDetector(mail),
            chat: ChatEntry(FakeMailbox.alice, 'Alice', true, subtitle: 'alice@example.com')));
    expect(find.text('alice@example.com'), findsOneWidget);
    expect(find.text('Your provider says this sender is probably forged.'), findsOneWidget);
    expect(find.text('Sender not confirmed'), findsOneWidget);
    const notice = 'Ordinary email: not encrypted. Turn on the lock to hide it.';
    expect(find.text(notice), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'See you');
    await tester.tap(find.byIcon(Icons.send));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(SelectableText, 'See you'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField).last).controller!.text, isEmpty);

    // an error keeps the text typed
    mail.refuse = const ServiceError('x', key: 'mail_no_network');
    await tester.enterText(find.byType(TextField).last, 'Again');
    await tester.tap(find.byIcon(Icons.send));
    await tester.pump(); // (the button still turns behind the message)
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('The mail server does not answer. Check your connection.'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField).last).controller!.text, 'Again');

    // secret mode: the notice about ordinary emails goes away
    await tester.tap(find.byKey(const Key('secret_toggle')));
    await tester.pumpAndSettle();
    expect(find.text(notice), findsNothing);
  });

  test('big images are made smaller, and still hide a secret', () {
    final big = img.Image(width: 900, height: 600);
    var v = 7;
    for (final p in big) {
      v = (v * 1103515245 + 12345) & 0x7fffffff;
      p.setRgb(v >> 8 & 255, p.x & 255, p.y & 255);
    }
    final cover = InputImage('photo.jpg', img.encodeJpg(big));
    expect(shrinkCover(cover, 900 * 600), same(cover)); // small enough: untouched
    final small = shrinkCover(cover, 100000);
    final (w, h) = imageSize(small);
    expect(small.name, 'photo.png');
    expect(w * h, inInclusiveRange(95000, 100000));
    expect(w / h, closeTo(1.5, 0.01));
    final r = hide(
        key: 'k', fileName: 'a.txt', data: Uint8List.fromList([1, 2, 3]), images: [small], storeNonce: true, extensions: {'.png'});
    expect(recover(key: 'k', images: [InputImage('x.png', r.images.single.png)]).data, [1, 2, 3]);
  });
}
