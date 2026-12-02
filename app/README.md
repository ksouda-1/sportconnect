# SportConnect Istanbul — app

Flutter app for the [API](../backend). Web in Project I, iOS and Android in Project II. English and Turkish.

## Run it

1. Start the backend first (see [`backend/README.md`](../backend/README.md)): `npm run dev` in `backend/`.
2. In `app/`: `flutter pub get`, then `flutter run -d chrome`.

The app calls `http://localhost:5000/api/v1`. For another server add `--dart-define=API_URL=https://example.com/api/v1`.

| | |
|---|---|
| Tests | `flutter test` (uses a fake backend, no server needed) |
| Code check | `flutter analyze` |
| Website files | `flutter build web --no-web-resources-cdn` → `build/web` |

## How it is organized

| Path | What |
|---|---|
| `lib/main.dart`, `lib/app.dart` | Start-up, and the list of pages with their addresses and login rules |
| `lib/api/` | `api_client.dart` makes every call to the backend; `models.dart` turns the answers into Dart classes |
| `lib/state/session.dart` | Who is logged in, language, unread notifications. Screens listen to it with `provider` |
| `lib/screens/` | One file per page |
| `lib/widgets/` | Parts used by several pages. `AsyncView` (loading, error, retry) and `ActionButton` (progress, errors) are used almost everywhere |
| `lib/l10n/strings.dart` | Every text, in English and Turkish |
| `lib/theme.dart` | Colors, fonts, shapes |
| `test/` | Unit tests, user flows, and a check that every page fits at phone, tablet and desktop width |

## Good to know

- The server decides everything. The app only hides buttons that would fail (`Match.actionFor` in `models.dart`).
- API error codes are translated with the key `err_<CODE>`. A test fails when the backend gets a code without a text.
- Times are always shown in Istanbul time, whatever the browser's time zone is.
- The login token is kept in the browser's local storage for up to 7 days.
