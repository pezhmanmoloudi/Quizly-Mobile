# Quizly-Mobile

Native Android and iOS app for [Quizly](https://github.com/pezhmanmoloudi/Quizly), built with Flutter.

> **Important: Quizly has no JSON API.** Quizly is a server-rendered Rails/Hotwire app (HTML pages, cookie
> sessions, Turbo Streams). This project does **not** modify the Quizly repository. So the app ships with a
> **built-in mock API** (`lib/core/mock/`) that follows a `/api/v1` contract with sample decks stored on the phone.
> Every screen, the offline queue and the error handling run against it exactly as they would against a real server.
> If Quizly gains that API later, switch to it with `--dart-define=API_MODE=live`.
> See [MIGRATION_MOBILE.md](MIGRATION_MOBILE.md).

## What works (Phase 1)

- Sign in and sign up. The token is kept in the Android Keystore / iOS Keychain (`flutter_secure_storage`).
- Deck list with "My decks" and "Explore" tabs, search, paging and pull to refresh. The first page is cached for offline use.
- Quizzes with multiple choice, written, true/false and matching questions, plus feedback, a summary and retake.
  Password-protected decks ask for the password. In the demo, the "Locked: Planets" deck uses `quizly123`.
- Offline: answers are saved on the phone and synced in order later. Unfinished quizzes resume after the app is killed.
- **Demo mode:** any email and a password of 8+ characters works. The Wi-Fi icon in the top bar **simulates offline**
  so you can try the offline queue on a real phone.

## Stack

| Concern          | Choice                                                                  |
|------------------|-------------------------------------------------------------------------|
| UI               | Flutter 3.50 (Material 3 via `material_ui`)                             |
| State management | Riverpod 3 (`Notifier` / `AsyncNotifier`)                               |
| HTTP             | `http` + `ApiClient` (`lib/core/api_client.dart`)                       |
| Data source      | `MockBackend` (default) or a live `/api/v1` server                      |
| Token storage    | `flutter_secure_storage`                                                |
| Offline cache    | `shared_preferences` (deck list, quiz session, pending answers)         |

```
lib/
  core/            config, ApiClient, errors, token storage, providers
  core/mock/       in-app mock /api/v1 server, sample decks, "simulate offline" button
  features/auth/   login/sign-up
  features/decks/  deck list (+ offline cache)
  features/quiz/   quiz screen, question widgets, QuizController (offline queue + sync)
test/              unit + widget tests, including a full demo-mode flow
.github/workflows/ CI (analyze + test) and APK/IPA builds
docs/              quizly-api-v1.patch: reference Rails implementation of the API (NOT applied to Quizly)
```

## Download a build for your phone (GitHub Actions)

The **Build mobile apps** workflow runs on every push to `main`, on every pull request, on `v*` tags, and when you start it by hand.

1. On GitHub, open **Actions → Build mobile apps**, then pick the latest green run. To start one yourself, click **Run workflow**
   (mode `mock`, or `live` plus a backend URL).
2. Under **Artifacts**, download:
   - `quizly-android-apk`: a zip containing `quizly-mock-<run>.apk`
   - `quizly-ios-ipa`: a zip containing the `.ipa`
3. Pushing a tag such as `v0.1.0` also attaches both files to a GitHub **Release**, which is easier to open on a phone.

### Install the APK on Android

1. Copy the `.apk` to the phone (unzip first), or open the Release page on the phone.
2. Tap it and allow **Install unknown apps** for your browser or file manager when Android asks.
3. Without signing secrets, every CI build is signed with a different throwaway key. **Uninstall the old version
   first**, or Android shows "App not installed". Add the Android secrets below to fix this.

With USB debugging on, you can also run `adb install -r quizly-mock-<run>.apk`.

### Install the IPA on iPhone

iOS only installs apps signed for your device. You have two options:

- **No Apple Developer account (free):** CI produces `…-unsigned.ipa`. Re-sign and install it with
  [Sideloadly](https://sideloadly.io) or AltStore using your Apple ID. With a free Apple ID the app stops opening after 7 days.
- **Apple Developer Program ($99/year):** add the iOS secrets below. CI then produces a signed **Ad Hoc** IPA
  (`release-testing`) for the devices registered in your provisioning profile. Install it with Apple Configurator, Finder
  (drag it onto the device), or an OTA link. For TestFlight, set the `IOS_EXPORT_METHOD` variable to `app-store-connect`.

### Optional secrets and variables (repo → Settings → Secrets and variables → Actions)

| Name                              | Kind     | Purpose                                                                         |
|-----------------------------------|----------|---------------------------------------------------------------------------------|
| `ANDROID_KEYSTORE_BASE64`         | secret   | `base64 -i upload.jks`, a stable signing key so updates install over old builds |
| `ANDROID_KEYSTORE_PASSWORD`       | secret   | keystore password                                                               |
| `ANDROID_KEY_ALIAS`               | secret   | key alias (e.g. `upload`)                                                       |
| `ANDROID_KEY_PASSWORD`            | secret   | key password                                                                    |
| `IOS_CERTIFICATE_P12_BASE64`      | secret   | Apple Distribution certificate + private key exported as .p12, base64          |
| `IOS_CERTIFICATE_PASSWORD`        | secret   | .p12 password                                                                   |
| `IOS_PROVISIONING_PROFILE_BASE64` | secret   | Ad Hoc (or App Store) `.mobileprovision`, base64                                |
| `IOS_TEAM_ID`                     | secret   | 10-character Apple Team ID                                                      |
| `IOS_BUNDLE_ID`                   | variable | defaults to `com.quizly.quizlyMobile`; must match the profile's App ID          |
| `IOS_EXPORT_METHOD`               | variable | `release-testing` (Ad Hoc, default), `debugging`, or `app-store-connect`        |
| `IOS_CODE_SIGN_IDENTITY`          | variable | defaults to `Apple Distribution`                                                |

## Build locally

### Prerequisites

- Flutter 3.50.1 (`flutter doctor`)
- Android: Android Studio or the command-line tools, Android SDK 36, JDK 17
- iOS (macOS only): Xcode 27. Plugins use Swift Package Manager, so CocoaPods is not needed.

### Run tests

```bash
flutter pub get && flutter analyze && flutter test
```

### Android phone over USB

1. On the phone, go to **Settings → About phone** and tap **Build number** 7 times. Then go to
   **Developer options → USB debugging** and turn it on.
2. Connect the phone, accept the prompt, and check with `adb devices`.
3. Run it or install it:
   ```bash
   flutter run                                   # demo mode, hot reload
   flutter build apk --release                   # → build/app/outputs/flutter-apk/app-release.apk
   adb install -r build/app/outputs/flutter-apk/app-release.apk
   ```

### iPhone

```bash
open ios/Runner.xcworkspace      # Runner → Signing & Capabilities: pick your Team, unique bundle id
flutter run --release            # with the iPhone connected and trusted
```

### Live mode (only if a Quizly server with /api/v1 exists)

```bash
flutter run --dart-define=API_MODE=live --dart-define=API_BASE_URL=http://192.168.1.20:3000
```

`http://` works only in debug and profile builds on Android. Release builds need HTTPS.
The default `API_BASE_URL` is `http://10.0.2.2:3000`, which is your computer as seen from the Android emulator.

## Release signing (local)

Create `android/key.properties` (git-ignored) to sign release builds with your own key. Without it, release builds
use the debug key.

```properties
storePassword=...
keyPassword=...
keyAlias=upload
storeFile=/Users/<you>/quizly-upload.jks
```

Use `flutter build appbundle --release` to build the `.aab` for Google Play.

## Troubleshooting

| Symptom                                   | Fix                                                                       |
|-------------------------------------------|---------------------------------------------------------------------------|
| Android: "App not installed"              | An older build signed with another key is installed. Uninstall it first.  |
| iOS: "Unable to install"                  | The IPA is unsigned or your device isn't in the profile. See the iPhone install section. |
| "Cannot reach the Quizly server"          | In demo mode, turn off the Wi-Fi icon (simulate offline). In live mode, check the URL, HTTPS, and network. |
