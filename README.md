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

| Workflow               | File                              | Runs on                                                 | Artifact             |
|------------------------|-----------------------------------|---------------------------------------------------------|----------------------|
| CI & Android APK       | `.github/workflows/ci.yml`        | pull requests, push to `main`, `v*` tags, manual run    | `quizly-android-apk` |
| Build iOS IPA          | `.github/workflows/build-ios.yml` | **manual run only**                                     | `quizly-ios-ipa`     |

`ci.yml` runs *Analyze & test* first, then *Android APK* builds and uploads the APK. A `v*` tag also attaches it to a
GitHub Release. GitHub only shows **Run workflow** for workflows that exist on the default branch (`main`). Until this PR
is merged, open the pull request's **Checks** tab to download the APK.

### Install the APK on an Android phone, step by step

1. On GitHub, go to **Actions → CI & Android APK** and open the newest run with a green check (or use the PR's **Checks** tab).
   To build on demand, click **Run workflow**, pick the branch, and choose mode `mock` (or `live` plus an `https://` URL).
2. Scroll to **Artifacts** and download **quizly-android-apk**. You get a `.zip` file.
3. Unzip it. Inside is `quizly-mock-<run>.apk`.
4. Get the APK onto the phone. You can email it to yourself, upload it to Google Drive, or use a USB cable
   (on a Mac, use Android File Transfer). Or open the GitHub run page directly in the phone's browser and download it there.
   A Release page is easier on a phone: push a tag such as `v0.1.0` and the APK is attached to it.
5. On the phone, tap the APK in **Files → Downloads**.
6. When Android says *"For your security, your phone is not allowed to install unknown apps from this source"*,
   tap **Settings**, turn on **Allow from this source**, and go back.
7. Tap **Install**, then **Open**. If Play Protect warns about an unknown app, choose **Install anyway**.
8. Sign in. In demo mode the login is already filled in (`demo@quizly.app` / `password123`).

Updating: until the Android signing secrets are set, each CI build is signed with a different throwaway key.
**Uninstall the old Quizly app before installing a newer APK**, or Android shows *"App not installed"*.

With USB debugging on, you can install from your computer instead: `adb install -r quizly-mock-<run>.apk`.

### Build and install the IPA on an iPhone

1. Go to **Actions → Build iOS IPA → Run workflow** and pick:
   - `signing`: `auto` (signed if all secrets exist, otherwise unsigned), `signed` (fails with a list of the missing
     secrets), or `unsigned`
   - `api_mode`: `mock` (or `live` plus a URL)
2. The **Preflight** step writes a table to the run summary: Xcode version, the dependency manager (Swift Package
   Manager, so no CocoaPods; if an `ios/Podfile` ever appears it runs `pod install`, or fails clearly if CocoaPods is
   missing), which signing secrets are missing, and whether the output is signed or unsigned. Missing secrets
   show up as a warning, or as an error when `signing=signed`. They never fail silently.
3. Download **quizly-ios-ipa** from **Artifacts**.
4. Install it:
   - **Unsigned** (`…-unsigned.ipa`, no Apple Developer account): open it in [Sideloadly](https://sideloadly.io) or
     AltStore on your computer, sign in with your Apple ID, and install it on the connected iPhone. Then on the phone go to
     **Settings → General → VPN & Device Management**, trust your Apple ID, and turn on **Developer Mode**
     (**Settings → Privacy & Security**). With a free Apple ID the app stops opening after 7 days.
   - **Signed Ad Hoc** (Apple Developer Program): the iPhone's UDID must be in the provisioning profile. Install the
     IPA with Apple Configurator, or in Finder by dragging it onto the device.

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
