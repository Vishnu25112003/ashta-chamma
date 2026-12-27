# Ashta Chamma — UI rebuild plan (approved 2026-12-27)

Structure inspired by mobile board-game hits (levels, arenas, entry fees, rewards); the look,
names and art are our own: brass, red felt, carved wood and cowries.

Decisions (approved): progress saved on the device; free game coins only (no real money, no ads);
vs Computer = practice (no fee, half XP); arena fees only in Online quick match;
pot split 60 / 30 / 10 %; font Baloo 2 (SIL OFL).

## Economy numbers
| Arena | Level | Fee | 1st / 2nd / 3rd |
|---|---|---|---|
| Village Courtyard | 1 | 50 | 120 / 60 / 20 |
| Town Chaupal | 3 | 200 | 480 / 240 / 80 |
| Temple Mandapam | 6 | 1,000 | 2,400 / 1,200 / 400 |
| Haveli Hall | 10 | 5,000 | 12,000 / 6,000 / 2,000 |
| Royal Durbar | 15 | 25,000 | 60,000 / 30,000 / 10,000 |

- Start: 500 coins, level 1. XP to next level = 100 + 50 x (level - 1).
- XP per game: 1st 60, 2nd 40, 3rd 25, 4th / out 10, +5 per capture. vs Computer / Pass & Play: half.
  Friends and Wi-Fi games: full XP, no fee.
- Daily reward streak (days 1-7): 100, 150, 200, 300, 400, 500, 1000 coins; a missed day resets.
- Free gift in the shop every 4 hours: 100 coins.
- Lucky Throw once a day: 1 up 25, 2 up 50, 3 up 100, Chamma (4) 200, Ashta (8) 500 coins.
- Rescue: under 50 coins and the gift is not ready -> 100 coins once a day.

## Phases and to-dos

### Phase 0 — Foundations
- [x] Download Baloo 2 (OFL) into art/fonts with its licence
- [x] art/source/build_ui.py: 9-slice panel / button / bar textures and rendered icons
      (coin, XP star, heart, trophy, gift, bag, pawn, home, profile, gear, lock, medals, chat)
- [x] Avatar portraits of the 4 characters (round, rendered from their .blend files)
- [x] scripts/ui/ui_kit.gd: theme (font, colours, styleboxes) and widget helpers

### Phase 1 — Profile, levels, coins, saving
- [x] scripts/meta/profile.gd autoload "Profile": name, avatar, level, XP, coins, stats,
      owned / equipped items, daily streak, timers; save to user://profile.cfg
- [x] Arena table, XP curve, prize split, reward logic as pure functions
- [x] Unit tests in tests/test_runner.gd (114 pass)

### Phase 2 — Home screen
- [x] Top bar: avatar, name, level badge, XP bar; coins with +
- [x] Arena carousel (swipe / arrows): name, fee, prize, lock "Level N"
- [x] Big round PLAY (online quick match in the chosen arena)
- [x] Mode buttons: vs Computer, Play with Friends (room code), Same Wi-Fi, Pass & Play
- [x] Side: Daily reward, Lucky Throw, Free gift
- [x] Bottom nav: Shop, Collection, Home, Leaderboard, Profile
- [x] 3D table behind the menu with a slow camera orbit
- [x] Offline fallback: server unreachable -> offer vs Computer

### Phase 3 — Matchmaking + online info
- [x] Net: player info (level, avatar) with every member; quick match per arena
- [x] Finding-players screen: 4 slots with avatar / name / level, pot, countdown, Cancel
- [x] Friends room and Wi-Fi lobby restyled with the same slots, code / IP shown big
- [x] Entry fee taken at game start; arena theme (cloth / pad / room tint)
- [x] Your avatar = your character at the table

### Phase 4 — In-game HUD
- [x] Corner player cards: avatar, name, level, 3 hearts, pawns home, "inside open" mark
- [x] Countdown ring around the current player's avatar (replaces the bar)
- [x] Roll chips restyled as brass tokens
- [x] Quick chat: fixed phrases, bubble over the card; online via Net (rate limited)
- [x] Pause menu: resume, settings, leave game

### Phase 5 — Results
- [x] Podium 1st / 2nd / 3rd with avatars and medals
- [x] Coins won counter, XP bar fill, level-up popup (shows unlocks)
- [x] Rematch / Home

### Phase 6 — Shop, Collection, rewards
- [x] Items: pawn styles, cowrie sets, board cloths (level- or coin-unlocked)
- [x] Shop (buy with coins, free gift timer), Collection (equip), applied in game
- [x] Daily reward popup, Lucky Throw on the real cowrie pad

### Phase 7 — Profile, Leaderboard, Settings
- [x] Profile: avatar picker, name, stats
- [x] Leaderboard: your records; global list "needs the online server"
- [x] Settings: graphics Low / High, sound / music / vibration switches, name

### Phase 8 — Test
- [x] Rules tests, menu-flow tests, screenshots of every screen (PC)
- [x] Android build (build/android/AshtaChamma.apk)
- [ ] Install on the phone, logs, FPS (phone not connected on 2026-12-27)

## Test scripts
- tests/test_runner.gd: rules + profile (headless)
- tests/menus_shot.gd, hud_shot.gd, extras_shot.gd, throw_ui_shot.gd: screenshots to tests/shots/
- tests/modes_test.gd: MODE=cpu | lan_host + lan_join | quick (ARENA=n for an arena match; needs a local server)

## Phase 9 — Royal reskin, loading and state pages (done)

The colours now follow the app logo: indigo-to-plum velvet, gold mandala line-work, gold frames and glossy candy buttons. Only the look changed; the save file and every feature are the same.

- **Art.** `art/source/build_ui.py -- <project> royal` makes:
  - `bg_royal`, `panel_royal`, `panel_plum` and `panel_inset`;
  - the `card_*` mode cards and the `btn_royal`, `btn_orange` and `btn_purple` buttons;
  - `bar_top` / `bar_bottom`, `ribbon`, `round_*` buttons and `glow_rays`;
  - the `wifi`, `wifi_off`, `cloud_off` and `search` icons;
  - from `art/ui/logo_src.png`: `logo`, `logo_title` (the gold title keyed off its background), `logo_board` (art for the arena cards) and the app icons `icon`, `icon_foreground` and `icon_background`.
- **Home layout.**
  - Top bar: avatar and level/XP, the logo title, coins with a "+" button, and a round settings button.
  - Left: round reward buttons with a red "ready" dot and a timer underneath.
  - Centre: the ribboned arena card with board art, then PLAY.
  - Right: four big glossy mode cards.
  - Bottom: the navigation bar.
  - The 3D table is not rendered while the menus cover it (`disable_3d`).
- **Loading screen.** `scenes/boot.tscn` is the new main scene. It shows the logo, a gold progress bar driven by a threaded load of `main.tscn`, and game tips. The Android boot splash is the logo.
- **State pages.** `HomeUI.show_state(kind)` covers these cases:
  - `offline`: no network;
  - `server`: the server can't be reached;
  - `lost`: the connection dropped;
  - `not_found`: 404, room not found;
  - `full`: the room is full;
  - `error`.

  Each page offers Try again, Play offline or Enter a code, and Home. `show_busy()` is the "Connecting… / Finding players…" overlay with Cancel.
- **Test.** `tests/states_shot.gd` covers the loading-screen handover, the 3D pause, every state page, a real unreachable server and a rejected room code.
