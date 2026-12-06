# Stress tests

Tests for many people using SportConnect at the same moment. They answer three questions:

1. **Can a match ever be overbooked?** (`races.js`)
2. **How much traffic does the API handle, and what breaks first?** (`load.js`, `endpoints.js`)
3. **How does the live beta hold up?** (`live.js`, gentle, read-only)

Results are saved as JSON in `results/`.

## Running them

The heavy tests run against a **separate local database** named `sportconnect_stress`. `lib.js` refuses
any database whose name doesn't end in `_stress`, and any hosted database, so your real data is never touched.

```powershell
# 1. Once: create the database and load the schema and pitches
createdb sportconnect_stress
$env:DB_NAME="sportconnect_stress"; npm run db:reset

# 2. In one terminal: an API on port 5055 that uses it
$env:DB_NAME="sportconnect_stress"; $env:PORT="5055"; $env:PUBLIC_API_URL="http://localhost:5055"; node server.js

# 3. In another terminal
$env:DB_NAME="sportconnect_stress"; node stress/races.js       # about 2 minutes
$env:DB_NAME="sportconnect_stress"; node stress/endpoints.js   # about 1 minute
$env:DB_NAME="sportconnect_stress"; node stress/load.js        # about 4 minutes
node stress/live.js                                             # 30 seconds, live beta, read-only
```

`load.js` settings: `STEPS=10,50,100` (users at once), `LOGIN_STEPS=1,5,20`, `STEP_SECONDS=15`.
Don't raise the numbers in `live.js`: the beta runs on a shared free server.

## Results (6 Dec 2026, a Windows laptop; database and API on the same machine)

### No overbooking: every race was won by exactly the right number of people

| Scenario | What happened, in each of 5 rounds |
|---|---|
| 200 players tap "Join" on a 5v5 match with 11 places left, all at once | exactly 11 joined, 189 got "match full"; the database held 12 of 12 |
| 100 hosts book the same pitch at the same hour, all at once | exactly 1 match created, 99 got "slot unavailable" |
| One player joins 5 different matches at the same hour, all at once | 1 joined, 4 got "schedule conflict" |
| 40 players join and leave one match nonstop for 15 s (2,786 requests) | never above 12 players in 607 checks; no server errors |

Row locks (`FOR UPDATE`), a unique index on active bookings and a no-overlap rule on slots keep this true.

### Browsing: about 950 requests a second, no errors up to 1,000 users at once

Logged-in players switching between the four most-used screens (match list, a match, pitches, my matches).

| Users at once | Requests/s | Median | Slowest 1% | Errors |
|---:|---:|---:|---:|---:|
| 10 | 918 | 10 ms | 23 ms | 0% |
| 100 | 986 | 95 ms | 217 ms | 0% |
| 250 | 950 | 249 ms | 504 ms | 0% |
| 500 | 919 | 536 ms | 1,088 ms | 0% |
| 1,000 | 837 | 1,171 ms | 2,471 ms | 0% |

Past about 100 users at once the server is at full speed; more users wait longer, but none get errors.

### What broke first, and the fixes

**1. The match list was 8 times slower than other screens.** For every match in the list the code checked
twice whether the pitch photo file existed on disk, and that check blocks the server. It now checks each
file once and remembers (`src/services/venuePhotos.js`).

| | Before | After |
|---|---:|---:|
| Match list alone, 50 users at once | 108 req/s, median 440 ms | 657 req/s, median 73 ms |
| All browsing, 100 users at once | 299 req/s, median 268 ms | 986 req/s, median 95 ms |
| All browsing, 500 users at once | 276 req/s, 4% errors | 919 req/s, 0% errors |

**2. A rush of logins stopped the whole API.** Checking a password takes about half a second of CPU on
purpose (bcrypt, cost 12), and `bcryptjs` does it on the thread that answers every request. With 20 people
logging in at once, every login took about 7 s and 60% timed out. At 50, all of them failed, and so did
browsing, even after the rush ended, because the server was still checking passwords for logins that had given up.

Now passwords are checked one at a time with a short queue. When more than 10 are waiting, the API answers
at once with `503 SERVER_BUSY` ("try again in a few seconds") instead of hanging (`src/services/passwords.js`).

| 50 logins at once for 15 s | Before | After |
|---|---|---|
| Logins that worked | 0 | 21 (about 2 a second, the most this laptop can do) |
| The rest | timed out after 10 s | told "busy" in about 0.4 s |
| Browsing during the rush | 0 req/s, all errors | still works (80 req/s, median 240 ms) |

Still to improve: the native `bcrypt` package checks passwords faster and on worker threads, so a login
rush would barely slow browsing down. It reads the existing password hashes as they are. (Not tried yet.)

### Live beta (Render free plan, Neon free plan)

20 visitors browsing for 30 seconds, reading only: 1,531 requests, **0 errors**, 51 requests/s,
median 364 ms (includes the trip to the server), slowest 1% 1,256 ms. After 15 minutes without visitors the
free server sleeps; the first visit then takes about 18 s. These numbers are from before the two fixes were deployed.
