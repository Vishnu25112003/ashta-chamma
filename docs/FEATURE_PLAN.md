# Feature plan

Decisions from our discussions. Only what the owner has confirmed goes under "Confirmed".
Build from that section; anything under "Open" still needs an answer.

## Confirmed

- **vs Computer, Pass & Play, Same Wi-Fi:** done, tested by the owner (2026-12-29).
- **Central server, for testing:** game server on Render, data and Google login on Supabase (2026-12-29).
  For launch, the game server moves to the owner's VM or a paid plan; Supabase can stay.
- **Coins:** the balance lives in the server's database. The phone asks, the server decides, the phone shows it.
- **Login:** guest first; Google sign-in is optional.
- **Leaderboard:** worldwide, ranked by online (arena) wins, all time.
- **Free coins:** today's amounts stay.

## Steps

1. [x] Accounts, coins and leaderboard on the server; tested on this computer with a local database.
2. [x] Server package (`Dockerfile`); tested locally with 512 MB of memory.
3. [ ] Owner creates the Supabase and Render accounts.
   - Supabase: run `server/schema.sql` in the SQL editor.
   - Render: web service from the Dockerfile, with `DATA_URL` = `https://<project>.supabase.co/rest/v1` and
     `DATA_KEY` = the secret key (`sb_secret_...`). The key goes only into Render, never into the app or git.
4. [ ] Put the server's `wss://` address in `Net.ONLINE_SERVER`, build the app, test on two phones on different networks.
5. [ ] Google sign-in. The database already keeps a backup of level, XP and stats, but the phone overwrites it on
   every contact: signing in on a new phone must load that backup first.

## How accounts work

- `scripts/net/accounts.gd` (server) keeps each player in the `players` table and runs the rules in `profile.gd`.
- A phone makes a secret on first contact; the database stores only its hash. Uninstalling loses it until step 5.
- The server decides coins, items and rewards (`SERVER_KEYS`). The phone decides name, level, XP and stats
  (`PHONE_KEYS`), because offline games count too, so never rank players by those.
- On first contact a phone's old local coins and items are replaced by a new account: 500 coins, starter items.
- After that, collecting or spending coins needs internet. Offline modes do not.
- The reward day changes at midnight in India for everyone.
- Test: `tests/accounts_test.gd` (needs PostgREST in front of a test database with `server/schema.sql`).

## Open

- **Leaderboard:** should wins against computer players (empty arena seats) count? Today they do.
- **Daily tasks:** which tasks and rewards, and which modes count.

## Not discussed yet

Friends by room code, play by link, reconnect, friends list, real-money purchases, ads for coins,
Play Store release.
