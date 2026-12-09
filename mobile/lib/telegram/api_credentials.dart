// The Telegram API identifiers of the Fog app itself (created once by the
// developer on my.telegram.org > API development tools), built into the app so
// that users only have to authorize Fog with their phone number, like any
// Telegram app.
//
// They are given when building, from mobile/telegram_api.json (not published,
// see telegram_api.example.json):
//   flutter build apk --release --dart-define-from-file=telegram_api.json
// Without them, the Messages tab asks for identifiers (developer builds).
const embeddedApiId = int.fromEnvironment('TG_API_ID');
const embeddedApiHash = String.fromEnvironment('TG_API_HASH');

bool get hasEmbeddedApi => embeddedApiId > 0 && RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(embeddedApiHash);
