# SportConnect Istanbul — API

Node.js (Express 5) + PostgreSQL. Football only (Project I).

## Setup

1. Install PostgreSQL 15+ and Node.js 20+.
2. `npm install`
3. Copy `.env.example` to `.env` and fill in the database password and a `JWT_SECRET`.
4. `npm run db:reset` — creates the database if needed, builds the schema, seeds universities and venues,
   generates slots and adds demo data. **It deletes all existing data.**
   Already have a database from before ratings, teams, chat or password resets were added? Run `npm run db:update` instead, which keeps your data.
5. `npm run dev` (auto-restart) or `npm start`.
6. Optional: `npm run db:samples` adds 18 sample players and a week of matches for a demo. It keeps all existing
   data; run it again when the matches are over.

The server keeps about 14 days of 60-minute slots for every venue, based on its opening hours. It tops them up
when it starts and then every hour.

### Demo accounts (local development only)

All use the password `Demo1234!`.

| Email | Notes |
|---|---|
| `ali@example.com` | Verified Altınbaş student; hosts a 7v7 tomorrow at 20:00 (Edirnekapı Surdibi) |
| `ayse@example.com` | Verified Altınbaş student; hosts a campus-only 5v5 tomorrow at 21:00 (Göztepe Spor Tesisleri) |
| `mehmet@example.com` | Not a student; can't join the campus-only match |

### Pitch photos

The seeded pitches are real, but nothing is booked with them: this is a demo. Their photos belong to the people who took
them and are published with their permission; the app shows each one's credit (`photo_credit` in `db/seed.sql`).
The files are in `backend/venue-photos/`. A venue without a photo file gets a drawn pitch.

### Tests

`npm test` runs the Jest + Supertest suite against a separate database, `sportconnect_test`
(set `TEST_DB_NAME` to change it), which it rebuilds before every run.

## Public beta

The beta runs on free plans: the database on [Neon](https://neon.tech), the API on [Render](https://render.com) (`render.yaml`), and the web app on GitHub Pages (`.github/workflows/web.yml`, at https://ksouda-1.github.io/sportconnect/).

- On first start, the API builds the tables and venues if the database is empty. It never touches a database that already has tables.
- With `SAMPLE_MATCHES=true`, it keeps at least 5 upcoming sample matches. The sample players get a random password that is never kept, so nobody can log in as them.
- Pitch photos are deployed with the API, with their credits.
- Render's free plan sleeps after 15 minutes without visits, so the first request after that takes about a minute.
- `db:reset` and `db:samples` refuse to run when `DATABASE_URL` is set.
- Render's free plan blocks SMTP (connections to mail servers time out), so the live API sends email through [Brevo](https://www.brevo.com)'s web API: set `BREVO_API_KEY`, and `MAIL_FROM` to the sender address confirmed in Brevo. When the key is set it wins over SMTP; locally, SMTP (for example Gmail) still works.

## Conventions

- Base path: `/api/v1`. Send `Authorization: Bearer <token>` on routes marked 🔒. Tokens last 7 days.
- Errors always look like `{ "error": { "code": "MATCH_FULL", "message": "...", "fields": { ... } } }`.
  `code` is stable, so the app can translate it (English/Turkish). `fields` appears on validation errors.
- Times are ISO 8601 in UTC. Date filters (`YYYY-MM-DD`) are calendar days in Istanbul time.

## Endpoints

### Auth
| Method | Path | Body | Notes |
|---|---|---|---|
| POST | `/auth/register` | `email, password, full_name, privacy_accepted: true, district?` | Password: 8+ characters with a digit and a special character. 201 → `{ token, user }` |
| POST | `/auth/login` | `email, password` | 401 `INVALID_CREDENTIALS`; 423 `ACCOUNT_LOCKED` after 5 failures (15 minutes) |
| POST | `/auth/forgot-password` | `email` | Always 202 `{ sent: true, expires_in_minutes: 30 }`, also for unknown addresses, so nobody can test who has an account. Active accounts get an email with a single-use link to the app (`PUBLIC_APP_URL/#/reset-password?token=…`). At most 3 links an hour per account; more requests get the same answer but no email |
| POST | `/auth/reset-password` | `token, password` | Same password rules as sign-up. 200 → `{ token, user }` (logged in). 400 `RESET_LINK_INVALID` / `RESET_LINK_USED` / `RESET_LINK_EXPIRED`. Closes the user's other open links and lifts a login lock |

Logging out means the app deletes its token. Tokens are not revoked one by one, but a password reset ends every login made before it (401 `INVALID_TOKEN`).

### My account 🔒
| Method | Path | Notes |
|---|---|---|
| GET | `/me` | Own profile, including `campus` (university) when verified |
| PATCH | `/me` | Any of `full_name, district, position, skill_level`; `null` clears a field |
| GET | `/me/matches?scope=upcoming\|past` | Matches I play in or host. `to_rate`: I can still rate it |
| GET | `/me/export` | KVKK: personal data as a JSON download |
| DELETE | `/me` | Body `{ password }`. Anonymizes the account, cancels hosted upcoming matches, leaves joined ones |

`position`: goalkeeper, defender, midfielder, forward. `skill_level`: beginner, intermediate, advanced.

### Players
| Method | Path | Notes |
|---|---|---|
| GET 🔒 | `/users/:id` | Public profile; no email addresses. `reliability`: `score` (1.0–5.0), `is_new` (fewer than 3 rated matches), `rated_matches`, `no_shows`, `honors` |

### Campus verification
| Method | Path | Notes |
|---|---|---|
| POST 🔒 | `/verification` | `{ edu_email }`. Sends a single-use link valid for 15 minutes. Errors: 422 `UNIVERSITY_NOT_RECOGNIZED`, 409 `EDU_EMAIL_TAKEN` / `ALREADY_VERIFIED`, 429 after 3 requests in an hour |
| GET | `/verification/confirm?token=` | The link in the email; shows a bilingual confirmation page |
| POST | `/verification/confirm` | `{ token }`, the same check in JSON for the app |

Subdomains count: `name@ogr.altinbas.edu.tr` matches Altınbaş (`altinbas.edu.tr`).

### Venues
| Method | Path | Notes |
|---|---|---|
| GET | `/venues?district=&format=` | List; `formats` shows what each pitch offers. `photo_url` is null without a photo file; `is_estimate` means price and formats are a guess |
| GET | `/venues/districts` | Districts that have venues, for filters |
| GET | `/venues/:id` | Details |
| GET | `/venues/:id/slots?date=YYYY-MM-DD` | That day's slots (today if `date` is left out): `open`, `booked` (with match summary), `maintenance`, `past` |

### Matches
| Method | Path | Notes |
|---|---|---|
| GET | `/matches` | Upcoming matches. Filters: `district, format, date` or `from`/`to`, `venue_id, has_space=true, campus_only=true` |
| GET | `/matches/:id` | Details and roster. `status`: open, full, cancelled, completed (after the end time). Each player has a `team` (A or B); `team_size` and `teams` (players per team) |
| POST 🔒 | `/matches` | `{ slot_id, format, skill_level?, description?, is_campus_only?, team? }`. The host joins automatically, in team A unless `team` says B |
| POST 🔒 | `/matches/:id/join` | `{ team? }`: A or B. Without it, the team with more room |
| POST 🔒 | `/matches/:id/team` | `{ team }`. A player in the match moves to the other team, before kickoff, if it has room |
| POST 🔒 | `/matches/:id/leave` | Not for the host. Only before kickoff; `left_late` is true within 4 hours of it |
| POST 🔒 | `/matches/:id/cancel` | Host only, before kickoff. Frees the slot; `cancelled_late` is true within 6 hours of it |

Rules: capacity per format (5v5 8–12, 7v7 12–16, 11v11 18–24; the minimum is a hint only) · the format must be one
the venue offers · one active match per slot · **409 `SCHEDULE_CONFLICT`** if you already have a match at that
time · campus-only matches are open only to verified students of the host's university · `price_per_player` is
indicative, since players pay at the venue · each team holds half the places (`TEAM_FULL` when the chosen one has none left).

Join errors: `MATCH_FULL`, `TEAM_FULL`, `ALREADY_JOINED`, `CAMPUS_ONLY`, `SCHEDULE_CONFLICT`, `MATCH_STARTED`, `MATCH_CANCELLED`.

### Match chat 🔒
Two rooms for each player in a match: `all` (everyone in it) and `team` (only their own team; the other team
can't read it). Players who left lose access. Writing closes 24 hours after the match ends, and messages are
deleted 30 days after it (`src/services/chat.js`). The app asks for new messages every few seconds.

| Method | Path | Notes |
|---|---|---|
| GET | `/matches/:id/chat?room=all\|team&after=<id>` | The last 200 messages, or those after a message id. Also `team` and `can_post` |
| POST | `/matches/:id/chat` | `{ room, body }`, 1–500 characters. At most 20 messages a minute |

Errors: `NOT_IN_MATCH` (403), `CHAT_CLOSED`, `CHAT_TOO_FAST` (429).

### Ratings and honor 🔒
For the players of a finished match.

| Method | Path | Notes |
|---|---|---|
| GET | `/matches/:id/ratings` | `status` (open, closed, revealed), `closes_at`, `players` I can honor, what I gave and, once revealed, `results`: the match average, how often I was honored (without names) and who didn't come |
| PUT | `/matches/:id/ratings` | `{ match_score, honors: [player_id], no_shows: [player_id] }`. `match_score` 1–5; the lists are optional. Replaces what I gave before |

Rules (in `src/services/ratings.js`; from SRS v2.1 BR-1 to BR-3, with honor in place of stars for players):

- Players can rate the match, honor others and report who didn't come for 24 hours after the end. Everything stays
  hidden until everyone has rated the match or the 24 hours are over, and can't be changed after that. A job checks
  this every 5 minutes.
- A player is a **no-show** when at least 2 players, and at least half of the others, say so. It replaces their honors.
- An opinion can never lower a score. An **honor** counts as 5 stars. Players you neither honor nor report get a small
  boost if you gave the match 4 or 5 stars: also 5 stars, but with less weight. A worse match changes nothing for them.
- The **reliability score** starts at 4.0, which weighs as much as 3 matches. Evidence: a match as above
  (5 stars; weight 1 for two or more honors, 0.5 for one, 0.25 for only good match ratings), a no-show (1 star,
  weight 1), leaving within 4 hours of kickoff (2 stars, weight 0.5) and cancelling within 6 hours (2 stars, weight 1).
  Old evidence slowly counts less.
- Honors from the same player for the same player count once in 14 days. So does a good match rating, which also
  doesn't count within 14 days of their honor.

Errors: `MATCH_NOT_OVER`, `NOT_IN_MATCH`, `MATCH_CANCELLED`, `RATING_CLOSED`.

### Notifications 🔒
| Method | Path | Notes |
|---|---|---|
| GET | `/notifications` | The latest 50 plus `unread_count`. Types: `player_joined`, `player_left` (to the host), `match_cancelled`, `ratings_open`, `ratings_revealed` (to players) |
| POST | `/notifications/:id/read` | |
| POST | `/notifications/read-all` | |
