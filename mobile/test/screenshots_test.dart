// Screenshots of the interface at the size of a Pixel 7, with the real fonts.
// Not part of the normal tests: run with
//   flutter test test/screenshots_test.dart --update-goldens --tags screenshots
// The pictures are written to test/screenshots/.
@Tags(['screenshots'])
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fog_mobile/main.dart';
import 'package:fog_mobile/version.dart';
import 'package:fog_mobile/mail/mail_format.dart';
import 'package:fog_mobile/mail/mail_service.dart';
import 'package:fog_mobile/messaging/chat_service.dart';
import 'package:fog_mobile/telegram/conversation_page.dart';
import 'package:fog_mobile/telegram/fog_store.dart';
import 'package:fog_mobile/telegram/key_page.dart';
import 'package:fog_mobile/telegram/telegram_page.dart';
import 'package:fog_mobile/telegram/secret_detector.dart';
import 'package:fog_mobile/telegram/telegram_service.dart';
import 'package:fog_mobile/ui/app_state.dart';
import 'package:fog_mobile/ui/home.dart';
import 'package:fog_mobile/ui/theme.dart';

import 'hermes_test.dart' show FakeMailbox;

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

/// A chat without Telegram: fixed messages, the picture comes from the fixtures.
class _FakeTelegram extends TelegramService {
  final List<ChatMessage> messages;
  _FakeTelegram(this.messages);
  @override
  Future<List<ChatMessage>> history(int chatId, {int before = 0, int count = 60}) async =>
      before == 0 ? messages : [];
  @override
  Future<void> openChat(int chatId) async {}
  @override
  Future<void> closeChat(int chatId) async {}
  @override
  Future<void> markRead(int chatId, List<int> ids) async {}
  @override
  Future<String> downloadPath(int fileId) async => File('test/fixtures/covers/photo.jpg').absolute.path;
}

/// A signed-in account with a few chats, two of them with deleted accounts.
class _FakeChats extends _FakeTelegram {
  _FakeChats()
      : super([
          for (final (id, out, text) in [(2, true, 'À bientôt !'), (1, false, 'Je supprime mon compte demain.')])
            ChatMessage(
                id: id, chatId: 2, date: DateTime(2026, 12, 1, 18, id), outgoing: out, kind: ContentKind.text, text: text),
        ]) {
    state = TgState.ready;
  }
  @override
  Future<List<ChatEntry>> chats({int limit = 200}) async => [
        ChatEntry(1, 'Alice', true,
            last: ChatMessage(
                id: 1, chatId: 1, date: DateTime(2026, 12, 12, 18, 30), outgoing: false, kind: ContentKind.text, text: 'On se voit demain ?')),
        ChatEntry(2, 'Deleted Account', true, deleted: true),
        ChatEntry(3, 'Projet Fog', false),
        ChatEntry(4, 'Deleted Account', true, deleted: true),
        ChatEntry(5, 'Bob', true),
      ];
}

class _FakeSecrets extends SecretDetector {
  final Map<int, Reveal> reveals;
  _FakeSecrets(super.tg, this.reveals);
  @override
  Future<Reveal> check(ChatMessage m, {bool confirmed = false}) async => reveals[m.id] ?? Reveal.none;
  @override
  Future<void> learn(Iterable<ChatMessage> list) async {}
}

void main() {
  setUpAll(_loadFonts);
  setUpAll(() => appVersion = 'M_0.0.1'); // fixed: the images do not change with each version

  /// Lets real asynchronous work (isolates: fingerprints) finish.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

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

  testWidgets('home', (t) => shot(t, 'fr', 'home_fr', () async {}));
  testWidgets('encrypt', (t) => shot(t, 'fr', 'encrypt_fr', () async {
        await t.tap(find.byKey(const Key('menu_crypto')));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField).at(0), 'secret');
        await t.tap(find.byType(TextField).at(0));
      }));
  testWidgets('decrypt', (t) => shot(t, 'fr', 'decrypt_fr', () async {
        await t.tap(find.byKey(const Key('menu_crypto')));
        await t.pumpAndSettle();
        await t.tap(find.text('Déchiffrer').first);
      }));
  testWidgets('settings', (t) => shot(t, 'fr', 'settings_fr', () async {
        await t.tap(find.byIcon(Icons.settings));
      }));
  testWidgets('messages (Telegram set-up)', (t) => shot(t, 'fr', 'messages_fr', () async {
        FlutterSecureStorage.setMockInitialValues({});
        await t.tap(find.byKey(const Key('menu_hermes')));
        await t.pumpAndSettle();
      }));
  testWidgets('conversation with a secret message', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'language': 'fr'});
    FlutterSecureStorage.setMockInitialValues({'chat_key_1': 'k'});
    final state = await AppState.load();
    final now = DateTime.now();
    ChatMessage msg(int id, bool out, int minutes, ContentKind kind, {String text = '', String file = '', int album = 0}) =>
        ChatMessage(
            id: id, chatId: 1, date: now.subtract(Duration(minutes: minutes)), outgoing: out, kind: kind,
            text: text, fileName: file, fileId: file.isEmpty ? 0 : 7, size: 2400000, albumId: album);
    final tg = _FakeTelegram([
      msg(9, true, 0, ContentKind.document, file: 'IMG_20261208_170307.png', album: 77),
      msg(8, true, 0, ContentKind.document, file: 'IMG_20261208_170306.png', album: 77),
      msg(7, true, 0, ContentKind.document, text: 'Le week-end en photos', file: 'IMG_20261208_170305.png', album: 77),
      msg(6, true, 1, ContentKind.text, text: 'Bien reçu, merci'),
      msg(5, false, 3, ContentKind.document, text: 'Regarde cette vue', file: 'IMG_20261208_101500.png'),
      msg(4, false, 5, ContentKind.document, file: 'IMG_20261208_165500.png'),
      msg(3, true, 9, ContentKind.text, text: 'Salut ! Ça va et toi ?'),
      msg(2, false, 10, ContentKind.text, text: 'Salut, ça va ?'),
      msg(1, false, 3 * 24 * 60, ContentKind.document, file: 'IMG_20261205_090000.png'), // older than the period
    ]);
    const sent = Reveal(SecretStatus.secret, text: 'Changement : on se retrouve au café.');
    final secrets = _FakeSecrets(tg, {
      5: const Reveal(SecretStatus.secret, text: 'Rendez-vous 18 h, quai nord.'),
      7: sent, 8: sent, 9: sent,
      4: const Reveal(SecretStatus.large, ids: {4}, bytes: 96 * 1024 * 1024),
    });
    await tester.pumpWidget(MaterialApp(
      theme: fogTheme(),
      debugShowCheckedModeBanner: false,
      home: ConversationPage(
          state: state, service: tg, secrets: secrets, chat: const ChatEntry(1, 'Alice', true)),
    ));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump();
    }
    await tester.tap(find.text('Touche pour afficher').first);
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump();
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('screenshots/conversation_fr.png'));
    // big secret: a warning before decrypting
    await tester.tap(find.text('Déchiffrer'));
    await tester.pumpAndSettle();
    expect(find.text('Message secret volumineux'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('screenshots/conversation_large_fr.png'));
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    // an image older than the period: searched only on request
    await tester.drag(find.byType(ListView), const Offset(0, 3000));
    await tester.pumpAndSettle();
    expect(find.text('Chercher un message secret'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('secret_toggle')));
    await tester.pump();
    await tester.enterText(find.byType(TextField).last, 'On change de lieu');
    await tester.pump();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('screenshots/conversation_secret_fr.png'));
  });
  testWidgets('hermes by email: sign-in, chats, conversation', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'language': 'fr', 'hermes_service': 'mail'});
    FlutterSecureStorage.setMockInitialValues({'chat_key_${FakeMailbox.alice}': 'k'});
    final state = await AppState.load();
    ChatMessage msg(int id, bool out, String text, {String? warning}) => ChatMessage(
        id: id, chatId: FakeMailbox.alice, date: DateTime(2026, 12, 1, 18, id), outgoing: out,
        kind: ContentKind.text, text: text, warning: warning);
    final mail = FakeMailbox([
      msg(3, false, 'Oui, à demain !'),
      msg(2, true, 'On se voit demain ?'),
      msg(1, false, 'Bonjour', warning: 'mail_sender_unknown'),
    ]);
    final tg = TelegramService();
    await tester.pumpWidget(MaterialApp(
      theme: fogTheme(),
      debugShowCheckedModeBanner: false,
      home: HermesScreen(
          state: state, telegram: tg, telegramSecrets: SecretDetector(tg), mail: mail, mailSecrets: SecretDetector(mail)),
    ));
    await settle(tester);
    await tester.enterText(
        find.descendant(of: find.byKey(const Key('mail_address')), matching: find.byType(TextField)), 'moi@gmail.com');
    await settle(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('screenshots/mail_login_fr.png'));
    await mail.signIn(const MailAccount(
        address: 'moi@gmail.com', password: 'x', servers: MailServers('imap.gmail.com', 'smtp.gmail.com')));
    await settle(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('screenshots/mail_chats_fr.png'));
    await tester.tap(find.text('Alice'));
    await settle(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('screenshots/mail_conversation_fr.png'));
  });

  Future<void> keyScreen(WidgetTester tester, Map<String, String> storage) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'language': 'fr'});
    FlutterSecureStorage.setMockInitialValues(storage);
    final state = await AppState.load();
    await tester.pumpWidget(MaterialApp(
      theme: fogTheme(),
      debugShowCheckedModeBanner: false,
      home: KeyPage(state: state, chat: const ChatEntry(1, 'Alice', true)),
    ));
    await settle(tester);
  }

  testWidgets('hermes: deleted accounts hidden, then shown dimmed', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'language': 'fr'});
    FlutterSecureStorage.setMockInitialValues({'chat_key_1': 'k'});
    final state = await AppState.load();
    final tg = _FakeChats();
    await tester.pumpWidget(MaterialApp(
      theme: fogTheme(),
      debugShowCheckedModeBanner: false,
      home: Scaffold(body: TelegramPage(state: state, service: tg, secrets: _FakeSecrets(tg, const {}))),
    ));
    await settle(tester);
    expect(find.text('Deleted Account'), findsNothing); // hidden by default
    expect(find.text('Afficher les comptes supprimés (2)'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('screenshots/hermes_chats_fr.png'));
    await tester.tap(find.byKey(const Key('show_deleted')));
    await settle(tester);
    expect(find.text('Deleted Account'), findsNWidgets(2));
    expect(state.showDeletedChats, isTrue); // kept for the next launches
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('screenshots/hermes_chats_deleted_fr.png'));
    // a deleted account opens read-only: no key question, no composer
    await tester.tap(find.byKey(const ValueKey('deleted_2')));
    await settle(tester);
    expect(find.byType(ConversationPage), findsOneWidget);
    expect(find.byKey(const Key('read_only')), findsOneWidget);
    expect(find.byKey(const Key('secret_toggle')), findsNothing);
    expect(find.text('Je supprime mon compte demain.'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('screenshots/conversation_deleted_fr.png'));
  });

  testWidgets('key: choice, QR code, password', (tester) async {
    await keyScreen(tester, {});
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('screenshots/key_choice_fr.png'));
    await tester.tap(find.byKey(const Key('create_qr')));
    await settle(tester);
    expect(find.byKey(const Key('key_qr')), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('screenshots/key_qr_fr.png'));
    await tester.tap(find.text('Annuler'));
    await settle(tester);
    await tester.tap(find.byKey(const Key('password_mode')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('generate_password')));
    await settle(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('screenshots/key_password_fr.png'));
  });

  testWidgets('key: a weak password is accepted, shown as not secure', (tester) async {
    await keyScreen(tester, {});
    await tester.tap(find.byKey(const Key('password_mode')));
    await settle(tester);
    Finder field(String k) => find.descendant(of: find.byKey(Key(k)), matching: find.byType(TextField));
    await tester.enterText(field('password_1'), 'azerty');
    await tester.pump();
    await tester.enterText(field('password_2'), 'azerty');
    await tester.pump();
    expect(find.byKey(const Key('password_insecure')), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('screenshots/key_weak_fr.png'));
    await tester.ensureVisible(find.byKey(const Key('save_password')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save_password')));
    await settle(tester);
    // saved anyway, and still shown as not secure on the key screen
    expect(find.text('Réafficher le mot de passe'), findsOneWidget);
    expect(find.byKey(const Key('password_insecure')), findsOneWidget);
  });

  testWidgets('key: current key', (tester) async {
    await keyScreen(tester, {'chat_key_1': ChatKey(KeyMode.qr, newQrSecret()).encode()});
    expect(find.text('Réafficher le QR code'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('screenshots/key_current_fr.png'));
  });

  testWidgets('help en', (t) => shot(t, 'en', 'help_en', () async {
        await t.tap(find.byIcon(Icons.help_outline));
      }));
}
