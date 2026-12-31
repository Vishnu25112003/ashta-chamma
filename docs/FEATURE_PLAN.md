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
- **Arenas:** 2 players, the winner takes both entry fees (2026-12-30). A 4-player match took 30 to 40 minutes, 2 players about 12.
- **House rules** (2026-12-31, the owner's): 6 pawns, 6 shells thrown by plain chance (1 to 6 up; all down = Ashta, 12).
  All up and all down give another throw. Pawns start outside; a player's first pawn of the match needs a 1, every later
  one (cut pawns too) a 1 or a 5. A cut pawn goes outside. Without a cut nobody passes the last outer square.
  Simulated matches take about a third longer than with 4 pawns and 4 shells.
- **Hold and tap** (2026-12-31, the owner's): two pawns of one player on a square hold it: no opponent can land there, but
  others can pass. X squares stay open for all. The player always taps the pawn to move, even with one choice.
  Added so that a match cannot get stuck: if no throw could move anybody, the inside opens for all.
- **No computer opponents in arenas** (2026-12-31): if nobody joins within 30 s, the search ends with
  "No players available", nothing is paid, and the player can try again.
- **Leaderboard counts wins against real players only.** If a real opponent leaves mid-match, the match still counts.
- **Daily tasks** (2026-12-30), every mode counts, new at midnight in India: play 2 games (50), win 1 (100),
  capture 3 pawns (50). The phone reports the progress, the server pays each task once a day.
- **Lost connection:** the turn timer waits up to 60 s per match, the game reconnects by itself and the seat is kept
  for 60 s; then a computer takes over. An arena winner is paid even while away. Test: `tests/rejoin_test.gd`.
  Not covered: closing the app and opening it again does not return to the match.

## Steps

1. [x] Accounts, coins and leaderboard on the server; tested on this computer with a local database.
2. [x] Server package (`Dockerfile`); tested locally with 512 MB of memory.
3. [x] Online setup (2026-12-29).
   - [x] Render: free web service `ashta-chamma-server` (Singapore, Docker, branch `online-accounts`; every push deploys).
     Address: `ashta-chamma-server-bpui.onrender.com`. It shares the account's 750 free hours a month with the other services.
   - [x] Supabase: free project `ashta-chamma` (Singapore), `server/schema.sql` has been run, `DATA_URL` is known.
   - [x] The Supabase secret key is in Render as `DATA_KEY` (2026-12-29). Never into the app, git or a chat.
4. [ ] The game uses the live address (`Net.LIVE_SERVER`; test scripts use a local server). Tested live (2026-12-29).
   Still to do: test on two phones on different networks.
5. [x] Google sign-in (commit c1a492f): signing in on a new phone loads the backup of level, XP and stats first.

## How accounts work

- `scripts/net/accounts.gd` (server) keeps each player in the `players` table and runs the rules in `profile.gd`.
- A phone makes a secret on first contact; the database stores only its hash. Uninstalling loses it until step 5.
- The server decides coins, items and rewards (`SERVER_KEYS`). The phone decides name, level, XP and stats
  (`PHONE_KEYS`), because offline games count too, so never rank players by those.
- On first contact a phone's old local coins and items are replaced by a new account: 500 coins, starter items.
- After that, collecting or spending coins needs internet. Offline modes do not.
- The reward day changes at midnight in India for everyone.
- Test: `tests/accounts_test.gd` (needs PostgREST in front of a test database with `server/schema.sql`).

## Not discussed yet

Friends by room code, play by link, friends list, real-money purchases, ads for coins,
Play Store release.
