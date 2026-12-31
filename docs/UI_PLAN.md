# Ashta Chamma — UI rebuild plan (approved 2026-12-27)

Structure inspired by mobile board-game hits (levels, arenas, entry fees, rewards); the look,
names and art are our own: brass, red felt, carved wood and cowries.

Decisions (approved): progress saved on the device; free game coins only (no real money, no ads);
vs Computer = practice (no fee, half XP); arena fees only in Online quick match;
arenas have 2 players and the winner takes the pot (changed 2026-12-30; it was 4 players, 60 / 30 / 10 %); font Baloo 2 (SIL OFL).

## Economy numbers
| Arena | Level | Fee | Winner |
|---|---|---|---|
| Village Courtyard | 1 | 50 | 100 |
| Town Chaupal | 3 | 200 | 400 |
| Temple Mandapam | 6 | 1,000 | 2,000 |
| Haveli Hall | 10 | 5,000 | 10,000 |
| Royal Durbar | 15 | 25,000 | 50,000 |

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

## Phase 9 — Royal reskin, loading and state pages (done; look replaced in Phase 10)

The colours now follow the app logo: indigo-to-plum velvet, gold mandala line-work, gold frames and glossy candy buttons. Only the look changed; the save file and every feature are the same.

- **Art.** `art/source/build_ui.py -- <project> royal` makes:
  - `bg_royal`, `panel_royal`, `panel_plum` and `panel_inset`;
  - the `card_*` mode cards and the `btn_royal`, `btn_orange` and `btn_purple` buttons;
  - `bar_top` / `bar_bottom`, `ribbon`, `round_*` buttons and `glow_rays`;
  - the `wifi`, `wifi_off`, `cloud_off` and `search` icons;
  - from `art/ui/logo_src.png` (emblem) and `art/source/logo_title_src.png` (gold title), also on their own with `logo` instead of `royal`: `logo`, `logo_title`, `logo_board` (art for the arena cards) and the app icons `icon`, `icon_foreground` and `icon_background`.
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

## Phase 10: wooden room look, portrait menus (done)

This replaces the Phase 9 purple look. The approved designs are in `docs/mockups/chatgpt_v2/`.

- **Flow.** Loading → Home (Play Online, vs Computer, Play with Friends, Same Wi-Fi, Pass & Play) → Play Online opens the arena page (fee, prizes, PLAY) → lobby → match.
- **Orientation.** Phones show menus and the lobby in portrait and turn to landscape for the match and its results. A PC window picks the layout from its shape. `UIKit.fit_window()` decides; `HomeUI._build()` rebuilds the pages when it changes.
- **Art.** `art/source/build_ui.py -- <project> room` draws the panels, bars, buttons, pills, ribbon and logo sizes, and cuts `art/source/chatgpt/icons_sheet.png` and `arenas_sheet.png` into icons and arena pictures. `art/ui/bg_room_tall.png` and `bg_room_wide.png` are used as they are.
- **Credits.** The room backgrounds, icon sheet, arena pictures and logo were generated with ChatGPT for this project.

## Phase 11: arena cards, avatars, versus screen and new table (done)

The approved designs are `arenas`, `lobby`, `versus` and `match` in `docs/mockups/chatgpt_v2/`.

- **Arena page.** One framed card per arena with the real prizes, XP, fee and rules ("i" opens them). Wide shows all five; portrait shows one, with swipe and peeking neighbours.
- **Avatars.** 12 portraits (`avatar_0..11`, `Profile.AVATARS`). Computer players get one that suits their name (`Net.BOT_AVATARS`).
- **Lobby and versus.** `UIKit.player_card()` draws both. `VersusUI` shows entry fees, prize pot, prizes, turn time and lives for 4 s before every match; offline a tap skips it. The server waits `Net.INTRO_SECONDS` before the first turn.
- **Table.** `bg_match.png` is a picture behind the 3D cloth, pawns and shells, with one fixed camera (`_aim_camera`) that puts your side at the bottom. Player panels sit in the corners and react (`_react`). The 3D people, chairs and room are no longer shown; their models are still in `art/models/`.
- **Art.** `build_ui.py -- <project> room` also cuts `frames_sheet`, `match_icons_sheet` and `avatars_sheet`. `build_assets.py -- <project> board pawn` makes the cloth (grid drawn over `board_cloth.png`) and the pawn.
- **Tests.** `tests/match_shot.gd` replaces `reactions_shot` and `face_shot`, which tested the 3D people.
- **Credits.** The sheets, avatars, cloth and table picture were generated with ChatGPT for this project. The avatars are invented people.

## Phase 12: fixes from the first phone test (2026-12-28)

- **Portrait only.** On phones every screen is portrait, the match included (this replaces the landscape match). `main._layout_match()` places the match UI and `_aim_tall()` fits the board between the player panels. A wide PC window keeps the wide layout.
- **Bottom bar.** Taller, with space above the tabs, so the open tab stays inside the bar.
- **Automatic moves.** `GameState.forced_move()`: with no pawn to choose, the game moves by itself, also with several throws waiting. When all pawns are at the start, the first pawn takes all the throws of that turn.
- **Way inside.** After a capture, pawns walk the whole outer ring (24 squares) and cross diagonally from the square before their start onto the X square, walk the whole middle ring past the other three X squares, then the inner ring clockwise and straight into the centre (owner's drawing, 2026-12-30). Online players and the server need the same version.

## Phase 13: one style everywhere (2026-12-28)

- **Results.** Full screen: `main._podium()` (carved podium, crown), `_result_row()` per player (own row gold), `_earnings_row()`, big buttons. Design: `docs/mockups/chatgpt_v2/results.png`.
- **Panels.** `UIKit.panel()` is the carved gold frame, `title_plaque()` the title, `row_box()` the gold-edged bar used for table rows, records, shop cards and daily rewards. The folded ribbon and the plain brown panels are gone.
- **Credits.** `results_sheet.png` and `state_icons_sheet.png` in `art/source/chatgpt/` were generated with ChatGPT for this game; `build_ui.py -- <project> room` cuts them (`PARTS`).

## Phase 14 — full pages, big collection, coin store (2026-12-28)

- **Full pages.** No page is a framed box any more. `home_ui._column()` is the scrolling column every page uses; `open_dialog()` now opens a full-screen page with a Back button (vs Computer, Pass & Play, Friends, Wi-Fi, Daily, Settings, Rules, avatars). Design: `docs/mockups/chatgpt_v2/pages.png`.
- **Choosing players.** `_choice()` cards show faceless people (`UIKit.avatar(-1 .. -4)`).
- **Profile.** One portrait with a pencil (opens `open_avatars()`), records as tiles, the three items in use.
- **Collection.** Tabs for pawns, cowries and cloths, 16 items each: 11 for coins from a level on, 5 premium (`inr`). Looks are in `scripts/meta/item_looks.gd`; card pictures: see Phase 15. Never rename an item id: saves store them.
- **Coin store.** The Shop tab and the + button. Packs in `Profile.COIN_PACKS`. No payment service is connected: `home_ui._buy_with_money()` takes no money and gives nothing. Connect Google Play Billing there.
- **Wi-Fi codes.** `Net.lan_code()` puts the last two parts of the host's address in the 4 letters, so the code alone finds the host on the same Wi-Fi. No address is shown anywhere; the server address is only `Net.LIVE_SERVER`.
- **Credits.** `pages_sheet*.png`, `cloths_sheet_*.png` and `skins_sheet.png` in `art/source/chatgpt/` were generated with ChatGPT for this game; `build_ui.py -- <project> room` and `build_assets.py -- <project> items pawn` cut and build them.

## Phase 15 — sound, rarity, real cowries, opponents' mat (2026-12-28)

- **Sound.** Autoload `Sfx` (`scripts/meta/sfx.gd`): `play(name)`, `music("menu" / "match")`, buses Music and SFX in `default_bus_layout.tres`, muted by the two settings. Every button taps by itself. All files in `audio/` are computed by `art/source/build_audio.py`; nothing was recorded or downloaded, so no licence applies.
- **Rarity.** `Profile.rarity()`: Common (below level 6), Rare (6-9), Epic (10+), Legendary (sold for money). Shop tabs: Coins, Pawns, Cowries, Maps (board cloths) with what you do not own yet; Collection shows everything. Both come from `home_ui._build_items()`.
- **Pawns.** 14 shapes (`PAWNS` in `build_assets.py`). Cards show their own colours; in a match the body takes the player's colour so nobody mixes them up.
- **Card pictures.** Blender photos of the match models: run `tests/dump_looks.gd`, then `build_assets.py -- <project> photos` (`PHOTOS=pawn_glass` for one), then import.
- **Cowries.** New model with a wide toothed mouth, like the logo. `studio.webp` is what shells and metal reflect.
- **Opponents' mat.** In portrait, opponents throw on `foe_pad` above the board; people on this phone throw at the bottom. The wide layout keeps one mat.
- **Credits.** `rarity_sheet.png` in `art/source/chatgpt/` was generated with ChatGPT for this game.
- **Chests.** `chests_sheet.png` in `art/source/chatgpt/` was generated with ChatGPT for this game (2026-12-31); `build_ui.py -- <project> chests` cuts it into `icon_chest_*.png`.
