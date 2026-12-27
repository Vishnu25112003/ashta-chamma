Gemini said

This is a complete, production-ready UI/UX blueprint for Ashta Chamma in Godot 4.8, translating your 33 current landscape screens into a cohesive portrait-first (1080×1920) mobile experience with a landscape switch (1920×1080) only for 3–4 player matches.

1. What Makes a Top Carrom-Style Mobile Game Look Polished

To match the readability and addictive flow of a hit mobile board game while keeping your original royal Indian identity:

Single Primary Focal Point: Every screen has one dominant hero action (e.g., PLAY on Home, the board on Match, the reward claim on Daily Reward). Secondary modes and utilities sit cleanly around it with smaller visual weight.

Thumb-Zone Ergonomics: On tall phones (20:9), the top 15% is strictly read-only status (profile, coins, settings). All frequent taps—mode buttons, PLAY, throw button, number chips, bottom nav—sit in the bottom 45–50%.

Visual Depth & Materiality: Avoid flat rectangles. Use a 3-layer tactile stack: dark outer drop shadow → beveled gold/brass trim → glossy top highlight with a rich inner gradient.

High-Contrast Typography & Chips: Light cream/white text with dark plum/indigo strokes (3–4px outline + subtle 2px drop shadow) guarantees instant legibility over patterned mandalas or the 3D wooden board.

Micro-Motion & Juice (Godot Tweens):

Buttons: Scale down to 0.94 on press with a snappy spring back (1.04 → 1.0), paired with a soft wood/brass click SFX.

Popups: Fade dimmed backdrop (0 → 0.65 alpha) while scaling modal from 0.85 → 1.0 with TRANS_BACK.

Rewards & Chips: Coin bursts arc from the prize into the top coin counter; collected throw chips slide and pop into the tray with a subtle glow pulse when active.

2. Shared Design System (1080×1920 Base)
Color Palette

Background & Surfaces

Deep Indigo Base: #141236

Royal Plum Midtone: #2A164A

Mandala Gold Linework (8–12% opacity): #D4AF37

Panel Fill (Royal Navy): #1D2B6E

Panel Inner Card / Slot: #131C4D

Dimmed Modal Scrim: #0A081E at 70% opacity

Gold & Brass Chrome

Highlight Gold: #FFE082

Primary Frame Gold: #E5B53A

Deep Brass Shadow: #8C5E14

Red Ribbons & Accents

Ribbon Face: #D63A3A

Ribbon Shadow/Fold: #8E1B1B

Glossy Candy Buttons

Primary Play / Confirm (Emerald): Top #7CEB4B → Mid #38B82E → Shadow #1E6B18

Online / Secondary (Gold-Orange): Top #FFD15C → Mid #F59B1A → Shadow #A65B08

Friends / Action (Ruby Coral): Top #FF7A7A → Mid #D93D4A → Shadow #871E28

Wi-Fi / Info (Royal Cyan): Top #5CE1FF → Mid #1B98E0 → Shadow #0E5485

Utility / Collection (Amethyst): Top #B980FF → Mid #7A42E0 → Shadow #461E94

Danger / Leave / Out (Crimson): Top #FF6B6B → Mid #C92A2A → Shadow #7A1414

Locked / Disabled (Slate): Top #8B92A5 → Mid #5A6070 → Shadow #363A45

Player Pawn Colors

Blue: #2F80ED | Green: #27AE60 | Red: #EB5757 | Yellow: #F2C94C

Text

Primary Cream: #FFF8E7 | Secondary Lavender: #C6C1E8 | Coin Gold: #FFD700

Typography (Baloo 2)

Logo / Display: ExtraBold 72–84px (gold gradient fill, #3D1C02 6px outline)

Ribbon Title: Bold 44–48px (white, #5C0E0E 3px outline)

Primary Button Label: ExtraBold 40–44px

Card Header / Arena Name: Bold 34–38px

Body / Rules Text: Medium 26–30px (never smaller than 24px)

Badges / Counters: Bold 24–28px

Components, Sizing & Safe Areas

Godot Stretch Setup: 1080×1920, Mode canvas_items, Aspect expand. Wrap HUD in a MarginContainer tied to DisplayServer.get_display_safe_area().

Safe Margins: Top notch clearance 64–96px (dynamic), Bottom gesture bar 48–64px, Side padding 36px.

Minimum Touch Target: 96×96px (ideally 112px+ for primary match controls).

Buttons:

Large Hero (PLAY, Claim): 560×128px, pill radius 64px, glossy top specular band.

Stacked Mode Buttons (Home): 960×136px, corner radius 32px, 12px vertical gap.

Small Action / Popup Buttons: 280–360×104px, radius 28px.

Circular Icon Buttons (Settings, Pause, Throw): 104–160px diameter.

Panels: 24px corner radius, 6px beveled gold border (#FFE082 top-left to #8C5E14 bottom-right), slight inner dark vignette.

Ribbons: Overlapping top center of modal panels by -36px height, folded swallowtail ends.

Icons: Thick, rounded 2.5D illustrated icons (gold coins, emerald hearts, wooden cowries, lock/unlock padlock, brass trophy).

3. Screen-by-Screen Blueprint (All 33 Screens)

Orientation Rule: Screens 1–18 and 22–33 are Portrait (1080×1920). Match screens 19–21 (and 27) have 2-player Portrait and 3–4 player Landscape layouts (detailed in Section 4).

Screens 1–3: Loading & Home

#1 Loading — Portrait

0–18%: Empty safe-area space with subtle floating gold mandala particles.

18–58%: Hero illustrated 3D Ashta Chamma board vignette (cowries + 4 colored pawns) centered, ASHTA CHAMMA gold wordmark directly below.

58–82%: Glossy gold progress bar (820×44px) with LOADING XX% label above it.

82–100%: Rotating gameplay tip text (Tip: Collect free coins every 4 hours...) and version number at bottom.

Touch: None (non-interactive).

#2 Home (Unlocked Arena) — Portrait (matches wireframe structure)

0–9% Top Bar: Left: Circular avatar + player name + XP star bar. Center: Compact coin pill (500) with green + (jumps to Shop). Right: Circular Settings gear (104px).

9–21% Logo: Centered ASHTA CHAMMA embossed gold wordmark.

21–30% Quick Reward Strip: 3 compact glossy pill badges side-by-side in one neat row (instead of the cluttered left sidebar from landscape): Daily Reward (red dot when ready), Lucky Throw, Free Coins (100 / countdown timer).

30–56% Hero Arena Card: Carousel with left/right arrows (Village Courtyard → Town Chaupal → Temple Mandapam → Haveli Hall → Royal Durbar). Shows arena artwork, Entry Fee 50 | 1st Prize 120, and big centered green PLAY button at the bottom of the card.

56–89% Stacked Mode Buttons (Thumb zone): 4 full-width glossy buttons inspired by your wireframe:

vs Computer (Gold-Orange)

Play with Friends (Ruby Coral)

Same Wi-Fi (Royal Cyan)

Pass & Play (Emerald)

89–100% Bottom Nav Bar: 5 tabs (Shop, Collection, Home active gold highlight, Leaders, Profile).

#3 Home (Locked Arena) — Portrait

Identical layout to #2, except the Arena Card artwork is dimmed with a large gold padlock overlay, requirement badge (Reach Level 3), and the green PLAY button swaps to slate-grey LOCKED.

Screens 4–7: Mode Setup Modals

All sit as centered Portrait popups (960px wide) over a dimmed Home backdrop, with a red swallowtail ribbon header and top-right X close button. Placed slightly lower (centered around 52–55% height) for easy thumb reach.

#4 vs Computer — Portrait Modal

Ribbon: vs Computer

Body: Short subtitle (Practice offline with smart AI), 3 large selectable pill cards in a row: 1 opponent, 2 opponents, 3 opponents (active one highlighted in gold border + emerald glow).

Bottom: Large green PLAY button (560×120px).

#5 Pass & Play — Portrait Modal

Ribbon: Pass & Play

Body: Short subtitle (Share this device and take turns), 3 selectable pills: 2 players, 3 players, 4 players.

Bottom: Large green PLAY button.

#6 Play with Friends — Portrait Modal

Ribbon: Play with Friends

Body: Top primary gold-orange button Create a Room. Divider (OR). Large 4-character input field (Room Code) beside a cyan Join button. Small server status line at bottom.

#7 Same Wi-Fi — Portrait Modal

Ribbon: Same Wi-Fi

Body: Short subtitle (No internet needed — one phone hosts). Big gold-orange Host a game on this Wi-Fi button. Below: IP input field (192.168.1.5) + cyan Join button.

Screens 8–9: Matchmaking & Room Lobby

#8 Finding Players — Portrait

0–12%: Top status bar (Finding players... starting in 28s) with animated pulsing dot.

12–24%: Arena title (Village Courtyard) + Entry 50 | 1st Prize 120 | Pot 200.

24–72%: 2×2 grid of large player slot cards (Ready / Searching... spinner with circular avatar frames).

72–86%: Note (Computer players fill empty seats when the timer ends).

86–100% (Thumb zone): Centered crimson Leave button.

#9 Room / Wi-Fi Lobby — Portrait

0–14%: Header (Share code with friends or Friends open Same Wi-Fi) + big glowing gold 4-Letter Room Code (or IP 192.168.99.33) with a Copy icon button.

14–64%: 2×2 grid of player slots showing host crown, player name, and Ready/CPU tag.

64–82%: Optional room toggles or status line.

82–100% (Thumb zone): Stacked or paired buttons: Add Computer (Cyan), Start Game (Green, host only), Leave (Crimson).

Screens 10–13: Meta Pages (Persistent Top Bar + Bottom Nav)

All share the Top Bar (0–9%) and Bottom Nav Bar (89–100%) from Home.

#10 Shop — Portrait (matches wireframe Shop sketch)

9–20%: Red ribbon Shop + Featured item banner card.

20–30%: Free coins strip (Free coins every 4 hours + green Collect 100 button).

30–40%: 3 clean category tabs: Pawns, Cowries, Board Cloths.

40–89%: 2-column scrollable grid of large product cards (item preview, name, gold price button, Owned checkmark).

#11 Collection — Portrait

9–20%: Red ribbon Collection + short subtitle (Tap an item you own to equip it).

20–30%: Same 3 category tabs (Pawns, Cowries, Board Cloths).

30–89%: 2-column scrollable grid. Equipped item has a glowing green border and EQUIPPED badge; owned items show an amethyst Equip button; locked items show a dimmed padlock + price.

#12 Leaderboard — Portrait

9–20%: Red ribbon Leaderboard.

20–89%: Single navy-gold panel showing Your Records rows (Games Won, Podium Finishes, Level, Most Coins Held, Best Win Streak) plus bottom note (World rankings appear once online server is live).

#13 Profile — Portrait

9–20%: Red ribbon Profile.

20–45%: Player identity card: Large avatar + editable Name field (Your name) + row of 4–6 selectable character portrait avatars.

45–89%: Level card (Level 1 + XP progress bar) and clean stat rows (Games Played, Wins, Win Rate %, Captures, Best Win Streak).

Screens 14–18: Popups & Lucky Throw

#14 Settings — Portrait Modal

Ribbon: Settings

Rows (large thumb-friendly toggles): Graphics (3-way pill: Auto / Low / High), Sound Effects toggle, Music toggle, Vibration toggle.

Footer: Small credit text & version.

#15 Daily Reward — Portrait Modal

Ribbon: Daily Reward

Grid: Days 1–6 in a 3×2 grid (so icons and coin labels are big and crisp on portrait), Day 7 spanning full width at the bottom as a grand gold jackpot card (1,000 coins).

Bottom: Wide green Claim 100 button.

#16 Lucky Throw (Ready) — Portrait

Full-bleed 3D table view framed vertically showing the player character and board.

0–12%: Top back arrow + gold title Lucky Throw.

76–94% (Thumb zone): Instruction pill (Roll daily cowries for free coins!) + large centered circular glossy THROW button (160px with cowrie icon).

#17 Lucky Throw (Result) — Portrait

Same vertical 3D scene as #16 with cowries settled on the mat.

Floating gold result burst near center: 3 UP • +100 Coins with confetti/sparkle tween and a green Collect button at the bottom.

#18 Connecting Overlay — Portrait Overlay

Dimmed backdrop over Home. Centered compact navy-gold card with animated spinning cowrie shell icon, Finding players... label, and crimson Cancel button.

Screens 19–21 & 27: Active Match HUD

See Section 4 below for exact 2-player Portrait and 3–4 player Landscape layouts.

#19 Match HUD (Player Turn — Thrower View)

#20 Match – Throw Button Active / Debug Header Cleaned

#21 Match – Board View (Pawn Selection)

#27 Online Match (Live Opponent Turn & Status)

Screens 22–26: In-Match Overlays & Results

#22 Quick Chat Menu — Portrait (2P) or Landscape (3–4P)

Semi-transparent floating grid (2×4 or 2×3) of royal purple quick-chat pill buttons (Ashta!, Chamma!, Nice move!, Good luck!, Oops!, Hurry up!, Well played!, Ha ha!) anchored right above the bottom-left chat icon.

#23 Chat Bubble — Match Overlay

Crisp white speech bubble with dark plum text pointing directly at the speaking player's card/avatar for 2.5 seconds with a pop-in tween.

#24 Pause Menu — Portrait Modal

Ribbon: Paused

Stacked big buttons: Resume (Green), Graphics 3-way pill (Auto/Low/High), Sound toggle, Leave Game (Crimson).

#25 Results Podium — Portrait (rotates back from Landscape)

0–15%: Red ribbon You Won! (or 2nd Place, etc.) + subtle confetti particles.

15–55%: Podium visual (1st raised in center with gold crown, 2nd left silver, 3rd right bronze, 4th/Out badge below). Each shows avatar, name, rank badge, and coin payout (+120).

55–72%: XP progress bar (+35 XP).

72–90% (Thumb zone): Two side-by-side or stacked glossy buttons: Play Again (Green) and Home (Amethyst).

#26 Level Up — Portrait Modal

Ribbon: LEVEL UP!

Center: Huge glowing gold star with new level number (2), unlock preview (Unlocked: Glass Pawns).

Bottom: Bright gold-orange Great! button.

Screens 28–33: Network & Error Popups

All share one clean Portrait Error Modal template (920px wide) over a dimmed mandala backdrop: Red swallowtail ribbon → big center vector icon (140px) → 2–3 lines of readable cream text → 1–2 rows of thumb-sized glossy buttons.

#28 No Internet: Ribbon You're offline | Icon: Crossed Wi-Fi | Buttons: Try Again (Green), Play Offline (Gold-Orange), Home (Amethyst).

#29 Server Unreachable: Ribbon Server unreachable | Icon: Cloud with red X | Buttons: Try Again (Green), Play Offline (Gold-Orange), Home (Amethyst).

#30 Connection Lost: Ribbon Connection lost | Icon: Broken Wi-Fi | Copy notes coins/level are safe | Buttons: Try Again (Green), Play Offline (Gold-Orange), Home (Amethyst).

#31 Room Not Found (404): Ribbon Room not found | Icon: 404 + magnifying glass | Buttons: Try Again (Green), Enter a Code (Gold-Orange), Create a Room (Cyan), Home (Amethyst) in a clean 2×2 grid.

#32 Room Full: Ribbon Room is full | Icon: Gold padlock | Buttons: Try Again (Green), Enter a Code (Gold-Orange), Create a Room (Cyan), Home (Amethyst) in a clean 2×2 grid.

#33 Error: Ribbon Something went wrong | Icon: Cloud with red X | Buttons: Try Again (Green), Home (Amethyst).

4. Match Screen Blueprints (2-Player Portrait vs. 3–4 Player Landscape)
A. 2-Player Match — Portrait (1080×1920)

(Follows your wireframe sketch directly)

0–6% Top Utility Bar: Left: Pause button (||). Right: Sound toggle & Quick Chat icon.

6–18% Versus Header:

Left Card (You): Circular avatar, 3 hearts (lives), lock/unlock icon (Locked / Unlocked), active turn gold ring + 10s radial timer ring.

Center: Stylized gold VS emblem.

Right Card (Opponent): Same compact stats mirrored.

18–72% Center 3D Board Viewport: Square 7×7 Ashta Chamma board filling full width (980–1020px wide) with crisp X safe squares, pawns, and clear breathing room for seated player avatars at top and bottom edges.

72–82% Collected Throw Chips Tray: Centered horizontal pill dock holding earned number chips (e.g., [8], [4], [2]). Player taps a chip (glows gold), then taps a highlighted pawn. Shows turn hint text (Your turn — throw the cowries).

82–98% Bottom Controls (Primary thumb zone):

Bottom-left: Quick Chat icon (96px).

Bottom-center/right: Large glossy circular THROW button (160px, cowrie shell icon + pulsing emerald ring when ready).

B. 3–4 Player Match — Landscape (1920×1080)

0–12% Top Corner Player Cards:

Instead of squeezing 4 long boxes across the top edge (which shrunk the board in your old screenshots), place 1 compact player card in each of the 4 screen corners (matching where the 4 players sit at the table):

Top-Left, Top-Right, Bottom-Left (above chat), Bottom-Right (above Throw).

Each card shows: Avatar + 10s radial timer border, Name, 3 Hearts, Lock/Unlock badge, and Rank badge (1st/2nd/3rd/Out) when finished.

Center 78% Viewport: Unobstructed 3D table and 7×7 board pushed higher and larger so players can easily tap pawns during Board View (#21).

Bottom-Center Chip Tray: Compact floating row of collected throw chips ([8] [4] [1]).

Bottom-Left Utilities: Pause (||) and Quick Chat icon.

Bottom-Right Primary Thumb Zone: Large circular glossy THROW button (168px) anchored comfortably for the right thumb.

Orientation Rotation Transition

When starting a 3 or 4 player match from Portrait Lobby (#8 / #9):

Fade to a brief 0.25s Deep Indigo curtain with a spinning gold mandala + small "Rotating board..." / cowrie icon.

Call DisplayServer.screen_set_orientation(DisplayServer.SCREEN_LANDSCAPE) in Godot.

Hold the curtain for 0.2–0.3s until the viewport confirms width > height, then fade in directly onto the 3D table fly-in camera.

When the match ends (before #25 Results Podium), do the exact reverse back to SCREEN_PORTRAIT so Results, Level Up, and Home are always upright.

5. Missing Screens & States to Add

To make the game feel 100% finished with zero dead ends, add these lightweight states:

Bonus Throw Streak Indicator (In-Match): Small 3-dot counter beside the active player's card showing consecutive Chamma/Ashta throws (● ● ○), warning before the 3-in-a-row turn cancel rule triggers.

Exit Confirmation Popup: Triggered when tapping Leave Game in #24 Pause (prevents accidental quits and warns about losing entry fee/hearts).

Insufficient Coins Modal: Shown when tapping PLAY on an arena whose entry fee exceeds current coins (buttons: Claim Free Coins / Shop / Lower Arena).

How to Play / Rules Quick Sheet: Accessible via an ? icon on Home or Pause, with 3 swipeable visual cards (Cowrie Values 1/2/3/4/8, Lock & Capture rule, 3-Life Timer rule).

Reconnecting Banner (In-Match): Non-blocking top yellow pill (Reconnecting... 10s) before jumping straight to #30 Connection Lost.

6. Recommended Image Generation Order

Once you approve this blueprint, we will generate polished, consistent UI images one page at a time in this order so every later screen inherits the exact same approved visual language:

Batch 1 — Core Identity: #2 Home (our anchor style sheet!) → #1 Loading → #3 Home (Locked Arena)

Batch 2 — Match Screens: 2P Portrait Match (#19/#21) → 4P Landscape Match (#19/#21) → #22 Quick Chat → #24 Pause

Batch 3 — Progress & Rewards: #25 Results Podium → #26 Level Up → #15 Daily Reward → #16/#17 Lucky Throw

Batch 4 — Meta & Lobby: #10 Shop → #11 Collection → #12 Leaderboard → #13 Profile → #8/#9 Finding Players & Lobby

Batch 5 — Modals & Error States: #4–#7 Mode Setup → #14 Settings → #28–#33 Error Popups

Everything is clear from your 4 sheets and wireframe! Let me know if you want to tweak any detail in this blueprint (colors, button order, or labels)—otherwise say approved and I'll generate #2 Home (Portrait) first.