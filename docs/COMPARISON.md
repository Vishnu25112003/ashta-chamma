# Ashta Chamma and Carrom Pool: full comparison

Made on 2026-12-31 from the owner's 31 Carrom Pool screenshots (`WhatsApp Unknown 2026-12-31 at 12.21.15 PM.zip`)
and the current code on the branch `online-accounts`. The screenshots are not stored in this project, because the
art belongs to Carrom Pool and they show other players' names and photos.

**This file is a comparison, not an approved plan.** Nothing in "Missing" is approved until the owner says so (section 9).

Status words: **Done** = in our game now. **Partly** = we have a smaller version. **Missing** = not in our game.

## 1. Summary

- The core game is done: modes, arenas, match, results, coins, shop, collection, accounts and world ranking.
- The biggest gaps are friends, events, chests, weekly prizes and extra win rewards.
- Payments do nothing yet. There are no ads.
- We follow the layout ideas only. Names, logos, icons and pictures must be our own.

## 2. Corrections to the earlier lists in chat

| Said earlier | Correct |
|---|---|
| Online rooms by code are not decided | Already built: Play with Friends, create or join with a 4-letter code |
| Home needs countdown timers | Free Coins already has a live countdown; the other reward buttons show their state |
| Make the photo open the Profile | Already works |
| Match needs a "clock is ticking" warning | A ring around the player's photo and a tick sound (last 3 s of your own turn) exist; only the text bubble is missing |
| Tips are missing | 7 tips are on the loading screen; the VS screen has none |
| Google sign-in is only a plan (`FEATURE_PLAN.md`, step 5) | The code is built; a full sign-in on a phone is not tested |

## 3. Page by page

### 3.1 Top bar
| Detail | Carrom Pool | Ashta Chamma | Status |
|---|---|---|---|
| Photo and level star | Yes | Yes, opens Profile | Done |
| Name and XP bar | Not in the bar | Yes | Done |
| Coins with + | Yes | Yes, opens the coin store | Done |
| Settings | Yes | Yes | Done |
| Gems with + | Yes | No | Missing |
| Inbox | Yes | No | Missing |

### 3.2 Home
| Detail | Carrom Pool | Ashta Chamma | Status |
|---|---|---|---|
| Main play buttons | 3 modes and 2 events | Play Online, vs Computer, Play with Friends, Same Wi-Fi, Pass & Play | Done |
| Offline play | Not shown | 3 modes without internet | Done, our strength |
| Free rewards | Button with a count badge | Daily Reward, Daily Tasks, Lucky Throw, Free Coins with a red dot | Done |
| Daily luck game | Lucky Shot, countdown | Lucky Throw, once a day | Done |
| Leaderboard | Button with "ends in" time | Tab in the bottom bar, no end time | Partly |
| Season pass bar | Yes, with points and time left | No | Missing |
| Side icons | Gift, prize shop, cup, card packs, film, spin, chest, offer, club, album | No | Missing |
| Offer pop-up | Frostfall Bundle, 179 rupees, carousel | No | Missing |

### 3.3 Bottom bar
| Carrom Pool | Ashta Chamma |
|---|---|
| Home, Friends, Equipment, Events, Shop | Shop, Collection, Home, Leaders, Profile |
| Number badges on tabs | No badges on tabs |

Equipment is the same idea as our Collection. Missing tabs: **Friends** and **Events**.

### 3.4 Arena page
| Detail | Carrom Pool | Ashta Chamma | Status |
|---|---|---|---|
| Swipe cards with art and name | Yes | Yes, 5 arenas, dots below | Done |
| Winner's coins, XP, fee, rules button | Yes | Yes | Done |
| Level lock | Not shown | Levels 1, 3, 6, 10, 15 | Done |
| Daily goal bar | 0 / 200, gives 25 tickets | Daily Tasks on their own page | Partly |
| Extra rewards | Tokens, cup points, card-pack chance (30%), tickets | Coins and XP only | Missing |
| Limited-time arena | "Limited Time Tier", 17 h left | No | Missing |
| Double-points tag | Yes | No | Missing |
| Mode switch | Disc Pool, Carrom, Freestyle | One rule set | Not needed |

### 3.5 Finding a player and VS screen
| Detail | Carrom Pool | Ashta Chamma | Status |
|---|---|---|---|
| Arena name, two photos, names, VS | Yes | Yes | Done |
| Prize pot | 400, coins gather | Pot counts up | Done |
| Level on the card | Not shown | Yes | Done |
| Players, seconds per turn, lives | Not shown | Yes, with a start countdown | Done |
| Clear label for computer players | Not shown | "COMPUTER"; no fee and no prize | Done, our strength |
| Tip | Yes | On the loading screen only | Partly |
| Daily streak of both players | Yes | No | Missing |
| Club | Yes | No | Missing |

### 3.6 Match
| Detail | Carrom Pool | Ashta Chamma | Status |
|---|---|---|---|
| Photo, name, turn timer | Yes | Yes, 10 s ring | Done |
| Prize in the middle | Yes | Yes | Done |
| Score | Pieces taken | Pawns home, hearts, lock for the inner ring | Done |
| Chat lines | Scrolling list | 8 lines: Ashta!, Chamma!, Nice move!, Oops!, Hurry up!, Good luck!, Well played!, Ha ha! | Done |
| Emojis | 6 seen, more by scrolling | No | Missing |
| Slow-player bubble | "Clock is ticking" | Ring for everyone; tick sound in the last 3 s of your own turn | Partly |
| Menu button | Yes | Pause: resume, settings, leave | Done |
| Reconnect | Not shown | Seat kept for 60 s, then a computer plays | Done |

### 3.7 Win and results
| Detail | Carrom Pool | Ashta Chamma | Status |
|---|---|---|---|
| Win moment on the board | "YOU WIN" band and confetti | Goes to the results page with a win sound | Missing |
| Results | Two photos, "Winner" | Podium, one row per player | Done |
| Coins and XP | Reward cards | Counter, XP bar, level-up pop-up | Done |
| Reward cards | Coins, points, card pack, tokens, chest | No | Missing |
| Victory chest | Yes, opened with an ad | No | Missing |
| Add opponent as a friend | Button on the photo | No | Missing |
| Play again | Not shown | Yes | Done |

### 3.8 Daily streak and free coins
| Detail | Carrom Pool | Ashta Chamma | Status |
|---|---|---|---|
| 7 days | Flames, full-screen pop-up after a match | Page with 7 cards | Partly |
| Special days | Chest on day 3, gems on day 7 | 100, 150, 200, 300, 400, 500, 1,000 coins | Partly |
| Timed free coins | 300, about every 3 hours | 100, every 4 hours | Done |
| Ad rewards | 5,000, then 8,000 coins, 5 gems, 1 chest | No | Missing |
| Help when out of coins | Not shown | 100 coins once a day when under 50 | Done |

### 3.9 Season pass
| Detail | Carrom Pool | Ashta Chamma |
|---|---|---|
| Free track and premium track | Coins, gems, chest / emojis, pieces, avatar, frame | Missing |
| Points bar, ranks, time left | Yes | Missing |
| Price | Premium 299 rupees, Premium+ 599 rupees | Missing |
| Extras | No ads, golden name | Missing |

### 3.10 Chests and cards
| Detail | Carrom Pool | Ashta Chamma |
|---|---|---|
| Chest slots | Yes, "Chest slots are full!" | Missing |
| Opening | Lid opens, cards come one by one, then "You Got" | Missing |
| Item pieces | Collect cards to unlock an item (2 / 7) | Missing; our items are bought whole |
| Types seen | Bronze, Pro, Master, Supreme, Collectors, Grand Master, Victory | Missing |

### 3.11 Profile
| Detail | Carrom Pool | Ashta Chamma | Status |
|---|---|---|---|
| Photo, name, level, XP | Yes | Yes | Done |
| Edit name and photo | Yes | Yes | Done |
| Games, wins, win rate, best streak | Yes | Yes, also captures, podiums, online wins, most coins | Done |
| Current win streak | Yes | Saved, not shown | Partly |
| Items in use | Striker and pieces | Pawn, cowrie, map | Done |
| Total winnings | Yes | No (we show most coins held) | Missing |
| Player ID | Yes | No (needed to add friends) | Missing |
| Country flag | Yes | No | Missing |
| Rank title | Trainee, Explorer, Elite, Mythic and more | No | Missing |
| Photo frames | 5 seen, 1 locked | One ring style | Missing |
| Medals, album tokens, club | Yes | No | Missing |

### 3.12 Characters (avatars)
| Detail | Carrom Pool | Ashta Chamma | Status |
|---|---|---|---|
| Number | 9 seen on the first page | 12 Indian portraits | Done |
| Style | Bright cartoon heads, square | Realistic portraits, round gold ring | Done, our own style |
| Own photo | Yes, the player's own photo is shown | No | Missing |
| Locked characters to earn | 3 seen | No, all 12 are free | Missing |
| "USING" mark | Green frame and tag | Gold ring and star | Done |
| Character names | None seen | None | Same |

### 3.13 Leaderboard
| Detail | Carrom Pool | Ashta Chamma | Status |
|---|---|---|---|
| World list | Weekly, by coins won | Top 50, all time, by wins against real players | Done |
| Your own place | Green row fixed at the bottom | Your number under the crown | Done |
| Country and Friends tabs | Yes | No | Missing |
| Leagues | Brass League, places in a small group | No | Missing |
| Clubs tab | Yes, up to 50 members | No | Missing |
| Weekly end time, prizes, last week's results | Yes | No | Missing |
| Flag, rank and club in each row | Yes | Photo, name, wins | Partly |

Weekly prizes seen (places 1 / 2 / 3-10 / 11-50):
League 6,000 / 3,000 / 1,000 / 300 coins. Country 1,000 / 750 / 200 / 75 gems. World 5,000 / 2,500 / 1,000 / 500 gems.
Friends (places 1 / 2 / 3 / 4): 1,500 / 750 / 400 / 300 coins.
Clubs (places 1 / 2 / 3 / 4-50): 5,000 / 2,500 / 1,000 / 500 gems.

### 3.14 Shop and collection
| Detail | Carrom Pool | Ashta Chamma | Status |
|---|---|---|---|
| Coin packs | 6 sizes | 6 sizes, 29 to 1,499 rupees | Partly: buying does nothing yet |
| Items | Strikers, pieces | 16 pawns, 16 cowries, 16 maps in 4 rarities | Done |
| Gem packs | 6 sizes | No | Missing |
| Chests for gems or money | 4 | No | Missing |
| Special offers carousel | 9 pages | No | Missing |
| Free changing rewards | "Royal Rewards", 6 cards, by ads | Free Coins only | Missing |
| First-purchase x2, "extra" tags | Yes | "Best value" ribbon only | Partly |
| Item powers | Force, Aim, Time | Looks only | **Keep it so**: nobody can pay to win |

The shop screenshot is only 135 pixels wide, so its small prices could not be read.

### 3.15 Friends
| Detail | Carrom Pool | Ashta Chamma | Status |
|---|---|---|---|
| Create or join a private room | Up to 4 players | Up to 4 players, 4-letter code | Done |
| Same Wi-Fi without internet | Not shown | Yes | Done, our strength |
| Friends list, search, add, remove | Yes | No | Missing |
| Invite button | Yes | The code is shown; no share button or link | Partly |
| Gifts tab, inbox tab | Yes | No | Missing |

### 3.16 Events
Our game has no Events page. The 10 events seen, and our nearest match:

| Event | What it does | Ashta Chamma |
|---|---|---|
| Login Calendar | Reward each day | Daily Reward |
| Golden Lucky Box | One free pick a day | Lucky Throw |
| Daily Missions | Tasks fill a chest | Daily Tasks (3 tasks, 200 coins) |
| Speed Dhamaka | Race to a target score | Missing |
| House of Champions | Special arena for cups | Missing |
| Cinema Party | Watch ads for rewards | Missing |
| Carrom Cricket | Score "runs" in matches | Missing |
| Sticker Rush | Collect card packs | Missing |
| Jackpot of the Month | Tickets for a spin | Missing |
| Prize Shop | Exchange tokens for prizes | Missing |

### 3.17 Other
| Detail | Carrom Pool | Ashta Chamma | Status |
|---|---|---|---|
| Rating pop-up | "1-4 stars" or "5 stars" | No | Missing (section 6) |
| Offline, lost, not found, room full pages | Not shown | 7 state pages | Done |
| Google sign-in | Not shown | In Settings | Built, not tested on a phone |

## 4. Numbers side by side

| Item | Carrom Pool | Ashta Chamma |
|---|---|---|
| Arena, fee and winner's prize | 100 and 200; 200 and 400; 11,000 and 20,000 | 50 and 100; 200 and 400; 1,000 and 2,000; 5,000 and 10,000; 25,000 and 50,000 |
| Free coins | 300 per about 3 hours | 100 per 4 hours |
| Level 7 XP bar | 929 | 400 |
| Currencies | Coins, gems, tokens, tickets, pass points | Coins |

In their 11,000 arena two fees make 22,000, but the winner gets 20,000: the game keeps 2,000. That stops coins from
piling up. Our winner gets everything. Think about this before adding more free coins.

## 5. What we do better: keep it

1. Three ways to play without internet.
2. Computer opponents are clearly marked and never take an entry fee.
3. Items change only the look, so matches stay fair.
4. A calm home page in one Indian maroon, gold and wood style.
5. The leaderboard counts only wins against real players.

## 6. Do not copy

- Names, logos, icons, avatars, frames and event art from Carrom Pool. Also the names "Carrom Pass", "House of Champions" and similar.
- The rating pop-up that separates 1-4 stars from 5 stars. It can break Google Play's rules; use Google's own pop-up.
- Paid chests with random items, unless the odds are shown before buying (Google Play rule).

## 7. Suggested final setup (draft)

- **Bottom bar:** Shop, Collection, Home, Friends, Events. Profile opens from the photo; Leaderboard gets a button on Home.
- **Step 1, look and feel:** new tabs, "YOU WIN" band with confetti, emojis, tip on the VS screen, streak pop-up,
  frames, rank title and flag on the profile.
- **Step 2, reasons to return:** chests earned by winning, weekly leaderboard with prizes, more tasks.
- **Step 3, friends:** player ID, list, add, invite link, gifts, inbox.
- **Step 4, money:** Google Play payments, then optional ads for a reward.
- **Later, with many active players:** gems, season pass, clubs, card album, special events, leagues.

Most of steps 2 and 3 also need new work on the server and in the database, not only new screens.

## 8. Before launch (not design)

- Test Google sign-in and an online match on two phones on different networks.
- Play Store: AAB build, privacy policy, a way to delete an account.
- Move the server off the free plan, which sleeps.
- Return to a match after closing the app.

## 9. Waiting for the owner

1. Money: `UI_PLAN.md` says "free game coins only (no real money, no ads)", but the shop shows rupee prices. Which is right?
2. Ads: yes, no, or only optional ads for a reward?
3. Is the new bottom bar OK (Leaders and Profile leave it)?
4. Characters: should some be locked and earned? May players use their own photo?
5. Which Carrom Pool pages matter most?
6. The details the owner said they have focused on: **not received yet**.

## 10. The 31 screenshots

The file name is `WhatsApp Image 2026-12-31 at 12.16.` + the part below.

| No. | File | Page | No. | File | Page |
|---|---|---|---|---|---|
| 1 | 02 | Event arena card | 17 | 09 | Chest result, "You Got" |
| 2 | 03 | Home | 18 | 09 (1) | Lucky Shot |
| 3 | 03 (1) | Arena card | 19 | 09 (2) | Profile: info |
| 4 | 03 (2) | VS screen | 20 | 09 (3) | Profile: avatars |
| 5 | 04 | VS screen with pot | 21 | 10 | Profile: frames |
| 6 | 04 (1) | Match | 22 | 10 (1) | Offer pop-up |
| 7 | 05 | Chat and emojis | 23 | 10 (2) | Leaderboard: leagues |
| 8 | 05 (1) | "YOU WIN" | 24 | 11 | Leaderboard: country |
| 9 | 06 | Results | 25 | 11 (1) | Leaderboard: world |
| 10 | 06 (1) | Victory chest | 26 | 11 (2) | Leaderboard: clubs |
| 11 | 07 | Results after the chest | 27 | 11 (3) | Leaderboard: friends |
| 12 | 07 (1) | Daily streak | 28 | 12 | Free coins and rewards |
| 13 | 07 (2) | Rating pop-up | 29 | 12 (1) | Shop, long page |
| 14 | 08 | Season pass | 30 | 12 (2) | Events, long page |
| 15 | 08 (1) | Buy the pass | 31 | 13 | Friends |
| 16 | 08 (2) | Chest opening | | | |

Not in the screenshots, so not compared: Equipment, Settings, Inbox, Club, Album, Spin.
