# SportConnect Istanbul

Graduation Project I (SWE497, Altınbaş University): find, host and join casual football (halı saha) matches.
Project I is football only; the wider plan is in the SRS v2.1.

- `backend/`: REST API, Express 5 on Node 22, PostgreSQL through `pg` with raw SQL (no ORM). Schema in `backend/db/schema.sql`.
- `app/`: Flutter web app (go_router, Provider). Every API call goes through `app/lib/api/api_client.dart`.
- Public beta: app on GitHub Pages, API on Render, database on Neon. **Render deploys are manual**: merging does not deploy.

## Commands

- API tests: `npm --prefix backend test` (Jest + Supertest, against the separate local test database).
- App tests: `cd app; flutter test`.
- API locally: `npm --prefix backend run start` (port 5000, database from `backend/.env`).
- Stress tests: see `backend/stress/README.md`.

## Rules

- **Never run `npm run db:reset` on `sportconnect_db`** or any database with real data: it drops every table.
- **Load and stress tests only against the local `sportconnect_stress` database**, never `sportconnect_db` and never
  the live site (`stress/live.js` is the one read-only exception, and its numbers stay as they are).
  Before sending load, read the API's start-up output and confirm which database it uses. Environment
  variables set through `cmd /c "set ..."` in `.claude/launch.json` did not reach the server, so it fell back to
  `DB_NAME` from `backend/.env`.
- **The user edits `backend/.env` themselves.** Never print, copy or commit values from `.env` / `.env.local`,
  connection strings, passwords or tokens. Listing key names is fine.
- **Commits, pushes, merges and pull requests need the user's explicit OK** each time.
- **No new third-party photos without the user's permission.** Venue photos are shown with their credit (`photo_credit`).
- Ask before installing packages.

## Code conventions

- Errors: throw an `ApiError` (`backend/src/errors.js`). The API answers `{"error": {"code", "message", "fields"}}`.
  A new code needs an `err_<CODE>` text in both English and Turkish in `app/lib/l10n/strings.dart`.
- Writes that span several rows run in `db.withTransaction` and lock what they change (`FOR UPDATE`).
  Lock several users in a fixed order (`ORDER BY id`) to avoid deadlocks.
- SQL values always go in as parameters (`$1`), never pasted into the query text.
- Times are `timestamptz`; days and opening hours are Istanbul time (`config.timeZone`).
- Rules that must never break (capacity, one match per pitch hour, no overlapping slots) are enforced by the
  database as well, not only in JavaScript.

## Docs and numbers

- Every number in a README, report or slide must come from a results file or a test the repo can rerun.
  Keep `backend/stress/README.md` in step with `backend/stress/results/*.json`. Never edit numbers in results files by hand.
- Write for a non-native English reader: short sentences, plain words.
