# Quizly-Mobile

Native Android and iOS app for [Quizly](https://github.com/pezhmanmoloudi/Quizly), built with Flutter.
It talks to the Quizly Rails backend through the JSON API at `/api/v1` (added in Quizly PR #136).

Phase 1 covers sign in and sign up, the deck list (my decks and explore, with search and paging), taking a quiz
(multiple choice, written, true/false, matching), error handling, and offline answers that are retried automatically.
Design notes are in [MIGRATION_MOBILE.md](MIGRATION_MOBILE.md).

## Stack

| Concern          | Choice                                                        |
|------------------|---------------------------------------------------------------|
| UI               | Flutter (Material 3, `material_ui`)                           |
| State management | Riverpod 3 (`Notifier` / `AsyncNotifier`)                     |
| HTTP             | `http` with a thin `ApiClient` (`lib/core/api_client.dart`)   |
| Token storage    | `flutter_secure_storage` (Android Keystore / iOS Keychain)    |
| Offline cache    | `shared_preferences` (deck list, quiz session, answer queue)  |

```
lib/
  core/            config, ApiClient, errors, secure token storage, providers
  features/auth/   login/sign-up screen, AuthController, AuthRepository
  features/decks/  deck list screen + controller + repository (with offline cache)
  features/quiz/   quiz screen, question widgets, QuizController (offline queue + sync)
test/              unit + widget tests (fake HTTP server, no device needed)
```

## Prerequisites

- Flutter 3.50+ (`flutter doctor` should show Flutter and the Android toolchain as OK)
- Android: Android Studio or the command-line tools, Android SDK 36, JDK 17
- iOS (macOS only): Xcode 27+, CocoaPods (`brew install cocoapods`), and an Apple ID for device signing
- A running Quizly backend with PR #136 merged or checked out

## Configure the API URL

The backend URL is set at build time:

```bash
--dart-define=API_BASE_URL=https://your-quizly-host
```

Without it, the default is `http://10.0.2.2:3000`, which is your computer's `localhost` as seen from the Android emulator.

## Run the tests

```bash
flutter pub get
flutter analyze
flutter test
```

## Install on a physical Android phone

### 1. Prepare the phone (once)

1. Go to **Settings → About phone** and tap **Build number** 7 times. Developer options are now on.
2. Go to **Settings → System → Developer options** and turn on **USB debugging**.
3. Connect the phone by USB and accept the "Allow USB debugging?" prompt.
4. Check that it shows up:
   ```bash
   adb devices          # lists your phone as "device"
   flutter devices
   ```

### 2. Run the backend where the phone can reach it

Use one of these:

- **Same Wi-Fi (development):** in the Quizly repo, run `bin/rails server -b 0.0.0.0 -p 3000`. Find your Mac's LAN IP with
  `ipconfig getifaddr en0` (for example `192.168.1.20`). The phone uses `http://192.168.1.20:3000`.
- **USB only:** run `adb reverse tcp:3000 tcp:3000`. The phone then uses `http://localhost:3000`.
- **Deployed server:** use its `https://` URL.

Plain `http://` only works in **debug** and **profile** builds (`usesCleartextTraffic` is turned on in
`android/app/src/debug` and `android/app/src/profile`). **Release builds need HTTPS.**

### 3a. Debug build (hot reload, local http backend)

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:3000
```

### 3b. Build an APK and install it

```bash
# Debug APK, works with a local http:// backend
flutter build apk --debug --dart-define=API_BASE_URL=http://192.168.1.20:3000
adb install -r build/app/outputs/flutter-apk/app-debug.apk

# Release APK, needs an https:// backend
flutter build apk --release --dart-define=API_BASE_URL=https://your-quizly-host
adb install -r build/app/outputs/flutter-apk/app-release.apk
# or: flutter install --release
```

You can also copy the APK to the phone and open it there. Android asks you to allow
"Install unknown apps" for your file manager or browser.

To get smaller APKs, one per CPU type: `flutter build apk --release --split-per-abi`. Most current phones use
`app-arm64-v8a-release.apk`.

### 4. Release signing

If `android/key.properties` is missing, release builds are signed with the **debug key**. That's fine for your own
phone but not for Google Play. To sign with your own key:

```bash
keytool -genkey -v -keystore ~/quizly-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Then create `android/key.properties`. It is git-ignored, so never commit it:

```properties
storePassword=...
keyPassword=...
keyAlias=upload
storeFile=/Users/<you>/quizly-upload.jks
```

Use `flutter build appbundle --release --dart-define=API_BASE_URL=...` to build the `.aab` for Google Play.

## iOS (macOS + Xcode)

```bash
brew install cocoapods
cd ios && pod install && cd ..
open ios/Runner.xcworkspace
```

In Xcode, open **Runner → Signing & Capabilities**, pick your Team, and set a unique Bundle Identifier. Then run on a
connected iPhone, or use:

```bash
flutter run --release --dart-define=API_BASE_URL=https://your-quizly-host
```

## Troubleshooting

| Symptom                                       | Fix                                                                                         |
|-----------------------------------------------|---------------------------------------------------------------------------------------------|
| "Cannot reach the Quizly server"              | Phone and Mac on the same Wi-Fi? Rails bound to `0.0.0.0`? Right IP in `API_BASE_URL`? macOS firewall allows port 3000? |
| Works in debug, fails in release              | Release builds block `http://`. Use HTTPS.                                                  |
| `INSTALL_FAILED_UPDATE_INCOMPATIBLE`          | The installed app was signed with a different key. Run `adb uninstall com.quizly.quizly_mobile` first. |
| `adb devices` shows `unauthorized`            | Unlock the phone and accept the USB debugging prompt.                                       |
