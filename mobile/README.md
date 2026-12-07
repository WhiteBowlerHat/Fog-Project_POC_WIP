# Fog Project — mobile version (Android / iOS)

Flutter app that hides any file in a set of PNG images, like the PC version.
**It is compatible with the PC version, both ways**: images made on a PC can be
decrypted on the phone, and images made on the phone can be decrypted on a PC.

| Encrypt | Decrypt | Settings | Help |
|-|-|-|-|
| ![](test/screenshots/encrypt_fr.png) | ![](test/screenshots/decrypt_fr.png) | ![](test/screenshots/settings_fr.png) | ![](test/screenshots/help_en.png) |

## What it does

- Two buttons at the top choose **Encrypt** or **Decrypt**; each panel keeps its
  contents when switching.
- **Encrypt**: key typed twice, *Nonce in the metadata*, *Non-native images*
  (JPG, TIFF, BMP, WEBP converted to PNG, formats chosen in Settings), file to
  hide, input images with their capacity (green ✓ OK / red missing amount),
  progress with Cancel, then the images are **shared** (share menu: Files,
  Drive, mail...). The nonce is shown, with a Copy button, when it is not stored.
- **Decrypt**: key, optional nonce, the received images (PNG only: a clear
  message says when a messaging app converted them), progress with Cancel, then
  the recovered file is **saved** where you choose, or shared.
- English / French, dark "sharp" theme of the PC version, work done in the
  background (the app never freezes).

Images must stay lossless PNG: send them **as files**, never as photos in a
messaging app (it converts them and the hidden data is lost).

## Code

```
mobile/
├── lib/
│   ├── engine/             # bit-for-bit port of fog/fastfog.py (pure Dart)
│   │   ├── keystream.dart  # XChaCha20, randbelow, position stream
│   │   ├── protocol.dart   # payload, HMAC, scrypt, errors
│   │   ├── images.dart     # decoding to RGB/RGBA, fingerprints, PNG + Nonce chunk
│   │   └── fog_engine.dart # hide() / recover()
│   ├── ui/                 # Flutter interface
│   └── main.dart
├── test/
│   ├── engine_test.dart    # the Dart engine against the Python engine
│   ├── widget_test.dart    # the interface
│   ├── screenshots_test.dart
│   └── fixtures/           # reference values and images made by the Python engine
└── tool/make_test_vectors.py
```

## Tests

```
flutter test --exclude-tags screenshots
```

`engine_test.dart` checks the Dart engine against values computed by the Python
engine (XChaCha20 keystream, scrypt, random draws, positions, HMAC,
fingerprints, required bits) and recovers files hidden by the Python engine. It
also writes the images it hides to `build/test_out/` so that the Python engine
can recover them. To regenerate the reference values (from the repository root):

```
python mobile/tool/make_test_vectors.py
```

Screenshots (Pixel 7 size): `flutter test test/screenshots_test.dart --update-goldens --tags screenshots`
(needs the `FLUTTER_ROOT` environment variable, for the fonts).

## Build

Flutter is installed in `C:\Users\theim\dev\flutter`; add `C:\Users\theim\dev\flutter\bin`
to the PATH to type `flutter` directly.

### Android (APK)

1. Install **Android Studio** (it installs the Android SDK), or only the
   command-line tools, then accept the Android SDK licenses:
   ```
   flutter doctor --android-licenses
   ```
2. Build:
   ```
   flutter build apk --release
   ```
   The APK is `build/app/outputs/flutter-apk/app-release.apk`. It is signed with
   the debug key: fine for your own phones, not for the Play Store.
3. Install it on the phone (copy the file and open it, or `adb install`).

### iPhone

Building for iOS needs a **Mac with Xcode** (Apple does not allow it from
Windows). On the Mac: `flutter build ios`, then install with Xcode (an Apple
account is needed to put the app on a real iPhone).
