# Implementation plan: new layout and features (2026-12-31)

From the owner's notes on 33 Carrom Pool screens, `COMPARISON.md` and the current code.
Layout ideas come from there; names, art and colours are our own (maroon, gold, wood).

## Rules for every phase

- The server decides everything of value (coins, gems, chests, pass, wins). The phone only asks and shows.
- No change to the network calls (RPCs), so the new app still works with the server that is live now. The new
  features need the new server.
- No database change: new values live in the `data` column of `players`. Friends use the first 8 characters of the player's id.
- Nothing pretends: buttons for payments and video ads say that they open with the Google Play release and give nothing.
- Money never buys a stronger game, only looks and gems.

## What the owner asked for, and where it goes

| Owner's image | Request | Phase |
|---|---|---|
| 2, 5 | Arena page: boxed rewards, entry fee, rules, daily goal, arrows | 3 |
| 4 | Home as picture cards with side icons, not a landscape-looking list | 3 |
| 6, 7 | Finding a player and VS: two portraits, both fees flow into the pot | 4 |
| 8, 9 | Match: chat bottom left, menu and help bottom right, emojis | 4 |
| 10 | "YOU WIN" band with confetti | 4 |
| 11, 12 | Result: winner against loser, add friend, reward cards, chest, 2x | 4 |
| 13 | Daily streak pop-up | 5 |
| 14 | Rate the game | 5 |
| 17, 18 | Free and premium pass, buy pop-up | 5 |
| 19, 20 | Chest opening and "You got" | 5 |
| 21 | Lucky Throw can miss: Give up or Try again | 5 |
| 22, 23, 24 | Profile with Info, Avatars and Frames; about 15 with level locks; show what you own | 6 |
| 25 | Offer pop-up when the game opens | 5 |
| 26 to 30 | Leaderboard: tabs, prizes, end time, your row fixed at the bottom | 6 |
| 31 | Free rewards as a pop-up with timers | 5 |
| 32 | Shop in sections: offer, chest slots, gems, coins | 6 |
| 33 | Events page | 6 |
| 34 | Friends: list, add, requests, gifts, invite and refer | 6 |

## Phases

### Phase 1: rules and saved data (`scripts/meta/profile.gd`) — done 2026-12-31
- Gems, chests (4 slots, opening time), pass (30-day season, 15 steps, free and premium), weekly wins,
  Lucky Throw miss and retry, 15 frames, avatar levels, rank titles, player code, country.
- Check: `tests/test_runner.gd`.

### Phase 2: server (`scripts/net/accounts.gd`, `net.gd`) — done 2026-12-31
- Rewards after an arena match, weekly prizes, leaderboard tabs, friends, gifts, referral.
- Check: `tests/accounts_test.gd` with a real test database.

### Phase 3: Home and arena page — done 2026-12-31
### Phase 4: finding a player, VS, match, win band, results — done 2026-12-31
### Phase 5: pop-ups and rewards — done 2026-12-31
### Phase 6: Profile, Leaderboard, Friends, Events, Shop, Collection — done 2026-12-31
- Check for 3 to 6: screenshots of every page at phone size, the wide layout, and the existing play tests.

### Phase 7: needs the owner
- Put the new server live (a push to `online-accounts` deploys it).
- Google Play Billing for rupee prices, and AdMob for 2x and free rewards: both need the owner's accounts.
- Then: Play Store page, so that the rating button has somewhere to go.

## Numbers

| Thing | Value |
|---|---|
| Start | 500 coins, 20 gems |
| Chest after an arena win | Wooden (1 h), Silver (3 h), Golden (8 h), by arena |
| Open a chest early | 2 gems for each hour left |
| Pass | 100 points a step, 15 steps, 30 days |
| Pass points | arena win 30, arena loss 15, daily task 20, daily reward 10 |
| Lucky Throw | 1 up 25, 2 up nothing, 3 up 100, Chamma 200, Ashta 500 |
| Lucky Throw again | 5 gems, only after a miss |
| Daily reward extra | day 3: 5 gems, day 7: 20 gems |
| Weekly world prizes | 1st 2,000 + 50 gems, 2nd 1,000 + 30, 3-10 500 + 15, 11-50 200 + 5 |
| Friend gift | 20 coins, once a day for each friend, at most 10 taken a day |
| Referral | new player 200 coins + 10 gems; the friend gets the same after the new player's first real arena match |

## Left out on purpose

- Clubs, card album, spin wheel, tickets, prize shop, leagues: empty without many players.
- "1-4 stars / 5 stars": can break Google Play's rules. We use one neutral "Rate" button.
- Paid chests: random items for money need published odds and more legal care.

## State (2026-12-31)

- Phases 1 to 6 are built and tested on this computer: unit tests, accounts, friends, lost connections, Wi-Fi, online
  quick match, and screenshots of every page at 720x1520 and 1280x720.
- The live server still runs the old version. Until it is updated, the new app shows "after the next update of the game
  server" for friends and weekly rankings, and arena wins give no chests, pass points or gems.
- Every price button and video button is there but gives nothing yet and says so (`_buy_with_money`, `watch_ad`,
  `STORE_URL` in `home_ui.gd`).
- Screenshot tests: `menus_shot`, `pages_shot` (sample players), `duel_shot` (two-player match), `hud_shot` (four players).
