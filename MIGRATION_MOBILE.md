# Quizly → Mobile migration notes

How the Quizly Rails app (Hotwire, server-rendered) maps to the native Flutter app.

## 0. Constraint: Quizly is not modified

Everything lives in this repo. **Quizly has no JSON API**, and adding one is out of scope, so:

- The app talks to a **mock `/api/v1`** that runs inside the app (`lib/core/mock/mock_backend.dart`). It has sample
  decks (`mock_data.dart`), stores its state in `shared_preferences`, and its question rules copy Quizly's
  `QuestionEngine`: up to 20 questions; multiple choice and matching need 4+ cards; true/false needs 2+.
- The mock speaks the HTTP contract in section 2, so repositories, the offline queue and error handling are the same
  code that would run against a real server. `--dart-define=API_MODE=live` switches the app to a real server.
- **What this means:** demo builds show sample data, **not** a user's real Quizly decks. Accounts are local to the
  phone (any email plus an 8+ character password).
- A WebView wrapper of the existing site was not chosen. It would reuse the web UI and its cookie login, but it would
  not give native screens or offline quizzes, which was the goal.
- `docs/quizly-api-v1.patch` is a ready Rails implementation of this contract, with RSpec request specs, written against
  Quizly `main` at commit `fa38c34`. It is **not applied** anywhere. Use it only if the Quizly owner decides to add the
  API, for example with `git am`.

## 1. Starting point (Quizly `main`, commit `fa38c34`)

- Rails 8.1, Hotwire (Turbo + Stimulus), Importmap. There was **no JSON API**.
- Auth: email/password (`has_secure_password`) plus Google/GitHub OmniAuth. The session is a signed `session_id` cookie
  pointing to a `sessions` row, valid for 90 days (`app/controllers/concerns/authentication.rb`).
- A "quiz" is a deck's **Test mode**. `Decks::TestSessionService` builds up to 20 questions with `QuestionEngine`
  (types: `multiple_choice`, `written`, `true_false`, `matching`). The web client posts one answer at a time to
  `TestAnswersController` and gets Turbo Streams back. The current test session id lives in the Rails cookie session.
- Access rules: `DeckPolicy` (private decks are owner-only) and `Decks::AccessService` (password-protected decks are
  unlocked through a flag in the cookie session).

## 2. API contract (`/api/v1`, JSON only). Implemented by the in-app mock; not available on Quizly

All endpoints except login and sign-up need `Authorization: Bearer <token>`.

| Method | Path                                   | Purpose                                                                           |
|--------|----------------------------------------|-----------------------------------------------------------------------------------|
| POST   | `/session`                             | Log in `{email_address, password}` → `201 {token, user}`; `401 invalid_credentials` |
| DELETE | `/session`                             | Log out (deletes the server session) → `204`                                      |
| POST   | `/registration`                        | Sign up `{email_address, password, password_confirmation}` → `201 {token, user}`; `422 validation_failed` with `fields` |
| GET    | `/me`                                  | Current user                                                                      |
| GET    | `/decks?scope=mine\|explore&q=&page=`  | 20 per page; `meta: {page, next_page, count}`. `explore` = public decks with cards |
| GET    | `/decks/:id`                           | One deck; `403` for someone else's private deck                                   |
| POST   | `/decks/:deck_id/test_sessions`        | Start or resume a quiz. Optional `restart: true`, `password`. `423 locked`, `422 empty_deck` |
| GET    | `/test_sessions/:id`                   | Quiz state and questions                                                          |
| POST   | `/test_sessions/:id/answers`           | `{answer, question_index}` → `200 {correct, correct_answer, test_session}`; `409 out_of_sync` with `test_session` |

Every error has the same shape: `{"error": {"code": "locked", "message": "<translated to the user's locale>"}}`.

Questions are sent **without** `correct_answer`, so grading stays on the server. A `matching` answer is a JSON
string that maps term id to definition text, for example `"{\"91\":\"Madrid\",\"90\":\"Paris\"}"`.

Example: in a 4-question quiz, `POST answers {answer: "Paris", question_index: 0}` returns
`200 {correct: true, test_session: {current_index: 1, score: 1}}`. Sending the same request again returns
`409 out_of_sync` with `current_index: 1, score: 1`, so the score is never counted twice.

## 3. Auth and token storage

- **Mock:** the token is `mock-<userId>-<random>`. Any email plus an 8+ character password signs in.
- **Reference patch:** the token would be `Session#signed_id(purpose: :api_token)`. It reuses the existing `sessions` table, so there is no
  migration. It is valid for 90 days from session creation (the same rule as the cookie) and is revoked when the
  session row is deleted (logout, or deleting the account).
- A cookie `signed_id` with a different purpose is rejected (spec in the patch).
- **Mobile:** the token is kept in `flutter_secure_storage` (Android Keystore-backed encrypted storage, iOS Keychain)
  and cached in memory (`lib/core/token_storage.dart`). The cached user profile is in `shared_preferences`.
- On `401 unauthorized` from any endpoint, the app clears the token and local data and shows the login screen.
- When the app starts offline with a stored token, it opens with the cached user instead of logging out.
- Reference patch: login and sign-up are rate-limited to 10 per 3 minutes, the same as the web (`429 rate_limited`).
- **Not in Phase 1:** Google/GitHub sign-in (needs native SDKs or an in-app browser plus an API token exchange
  endpoint), password reset (send users to the web page), and refresh tokens. Tokens simply expire after 90 days.

## 4. CORS

**Not needed.** Native HTTP clients do not send a browser `Origin`, and the API is token-based (no cookies,
no CSRF). The app does not add CORS headers. Add `rack-cors` only if a browser client (Flutter web or a SPA) is
ever served from a different origin.

`ActionController::API` also skips `allow_browser`, CSRF and the CSP, which only apply to HTML pages.

## 5. Offline behaviour

| Area        | Behaviour                                                                                                        |
|-------------|-------------------------------------------------------------------------------------------------------------------|
| Deck list   | Page 1 of each tab (without a search) is cached. When offline, the cached list is shown with an "Offline" banner. Search and "load more" need the network. |
| Start quiz  | The server session (all questions) is cached per deck. If the server can't be reached, the cached unfinished session is resumed. |
| Answering   | Online: graded right away. Offline: the answer goes into a persistent queue (`quiz.pending.<id>`), the app moves to the next question, and shows "Saved offline". |
| Sync        | Queued answers are replayed **in order**, with their `question_index`. Sync runs on the next answer, every 15 s while answers are queued, when the app comes back to the foreground, on the Retry button, and on the summary's "Sync now". A `409` means the server already has that answer, so it is dropped. |
| Finish      | The score is shown only after all queued answers are synced. Until then: "N answers are waiting to sync". |
| App killed  | The queue and session survive in `shared_preferences`. Reopening the deck resumes at `server index + queued`.   |
| Logout      | Clears all local data, including any answers that were never synced and (in demo mode) the mock accounts and quizzes. |
| Simulate    | Demo builds have a Wi-Fi toggle in the top bar that makes the mock server unreachable, so you can test all of the above on a phone. |

## 6. Deep links (Phase 2, not implemented)

- Recommended: Android App Links and iOS Universal Links for `https://<host>/decks/:id`. Open the deck, or its quiz
  (`/decks/:id/test`), in the app.
- Backend: serve `/.well-known/assetlinks.json` (Android, with the release key's SHA-256) and
  `/.well-known/apple-app-site-association` (iOS Team ID plus bundle id), both from `public/`.
- App: add intent filters (`autoVerify=true`) in `AndroidManifest.xml` and Associated Domains in Xcode. Handle the
  link with `go_router` or the `app_links` package.
- Password reset links (`/reset-password/:token`) can keep opening in the browser.

## 7. Push notifications (Phase 2, not implemented)

- Quizly has in-app `Notification` records and `NotificationPreference` (study reminders, streaks/badges, follows),
  delivered by email or in the web app. Nothing is pushed to devices yet.
- Plan: Firebase Cloud Messaging (FCM covers Android, and iOS through APNs).
  - Backend: add a `device_tokens` table (user, platform, token, last_seen_at) and
    `POST/DELETE /api/v1/device_tokens`. In `CreateNotification`, add a Solid Queue job that sends through the FCM HTTP v1 API.
    Respect `NotificationPreference` (add `push_*` flags).
  - App: `firebase_messaging`, ask for permission after the first finished quiz (not at launch), register the token
    after login, and remove it on logout.
  - Store setup: the APNs key in the Firebase console, `POST_NOTIFICATIONS` permission on Android 13+.

## 8. Not migrated yet

Study mode (SM-2 spaced repetition), Learn mode, Match game, deck/card editing, folders and tags, imports and exports,
profiles and follows, notifications inbox, achievements, account settings, avatar upload. All of these still work on
the web. Each needs its own API endpoints before it can come to mobile.
