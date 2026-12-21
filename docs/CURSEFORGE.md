# Pineapple Express Loot

**The Pineapple Express loot system in one addon: soft reserves that grow every week you keep them, +1 caps after a main spec win, and roll popups for the whole raid.**

Pineapple Express Loot was built by and for the guild **Pineapple Express** on **WoW Forever**. It runs our whole loot night from start to finish: Softres.it reserves, weighted rolls, win caps, awards, trades and the history behind them. Any guild that likes the same rules is welcome to use it.

---

## How the Pineapple loot system works

### Soft reserves that reward patience
- Every raider reserves **2 items** on Softres.it each week.
- Each raid week you keep reserving the same item adds to your **weeks** for it. Skipped weeks and swapping your other reserve don't reset it.
- The more weeks you have, the higher you roll when you click **Reserve**:

| Weeks reserved | Your roll |
|---|---|
| 1 | 1–100 |
| 2 | 20–120 |
| 3 | 50–150 |
| 4 | 90–190 |
| 5 | 140–240 |
| 6 or more | 200–300 |

- Winning the item spends those weeks. Nothing is ever deleted: the full history stays.

### +1 caps keep loot moving
- Each raider gets **1 main spec armor win** and **1 main spec weapon or trinket win**. After that you have a **+1** in that category and roll behind everyone else, off spec included.
- Up to **2 reserve wins**.
- Off spec and transmog wins are unlimited.
- Officers reset +1s and weeks only when they choose, for one player or the whole raid.

### Roll order
**Reserve > BiS (optional) > Main spec > Off spec > Main spec with a +1 > Transmog**

The order, the buttons, their `/roll` numbers and what each one counts as are all set by the master looter.

---

## Features

### For raiders
- **Roll popup:** when a roll starts you see the item, what you're wearing in that slot, and one button per choice. Your Reserve button shows your weighted range and only appears on items you reserved.
- **Live roll list:** everyone's choice and roll, grouped in the order the loot will go, so you always know where you stand.
- **Change your mind:** switch to Pass any time, or to another choice before you roll.
- **No addon? Still fine.** Raiders without it type the `/roll` number from the raid message (by default `/roll 100` MS, `/roll 99` OS, `/roll 98` TMog) and are ranked correctly.
- **Look things up:** your reserves, weeks, wins and +1s, plus everyone else's, read only.
- Whisper the master looter **`!sr`** for your reserves and weeks, or **`!plusone`** for +1s.

### For the master looter
- **Start a roll** with Alt+Click on an item in your bags or the loot window, or from the trade timers window.
- **Roll window:** the suggested winner, every roll checked against the right range, groups clearly marked, and anyone who can't use the item set aside. Pick someone else with one click: overrides are logged.
- **Award in one click:** hands the item over by master loot or queues it for trade, records the win and shows the winner the "You won" toast.
- **Configurable roll buttons:** rename them, change their `/roll` numbers, reorder them, add a **BiS** button above main spec, or add your own (up to 6).
- **Trade timers:** every tradable item in your bags with its 2-hour timer, what's still to roll first, and what's awarded but not handed over yet. One button posts what's left to roll in raid chat.
- **Trades handle themselves:** the trade window fills itself with the right item, and completed trades are detected, including manual ones and items the winner passes on.
- **Trades window, the hand-over log:** every award from tonight as a short timeline: dropped, awarded to who, traded (and passed on, if the winner gave it away). Anything not handed over after a few minutes turns red, with **Mark handed over** for items given some other way.
- **Mismatches:** flags a trade of an item nobody was awarded, and an award that was never handed over, so nothing quietly goes missing. Officers accept or dismiss each one.
- **Boss loot announcements** to raid chat, with who reserved each item.
- **Auto-loot rules** for the junk and the items you always send to the same person.

### For officers
- **Award history** for every item, including every roll that was made on it, not just the winner's.
- **Fix awards and +1s** after the raid, with every change logged.
- **Live sharing:** the master looter's data reaches everyone in the group automatically. No exporting and pasting during the raid.
- **Export and import** a sync string, with a side-by-side review of any differences before anything changes.

### Quality of life
- **Minimap button** with a count of loot still to roll. Click for a quick menu, drag it anywhere around the minimap.
- Keybindings for every window, plus closing the current roll, re-rolling it and announcing open items.
- Settings profiles you can share with other officers.
- Every window can be scaled with the grip in its corner and closes with Escape.

---

## Getting started

1. Install the addon and restart the game fully.
2. Type **`/pxl`** (or click the minimap button).
3. **Master looter:** import this week's reserves under **Reserves > Import** (paste the Softres.it export).
4. Loot a boss and Alt+Click an item to start a roll. Everyone running the addon gets the popup.
5. Click a winner and **Award**. The rest is tracked for you.

Everyone in the raid should run the **same version**: the popup, the roll buttons and live sharing talk to each other.

---

## Commands

| Command | What it does |
|---|---|
| `/pxl` or `/pl` | Open or close the window |
| `/pxl roll` | Roll window |
| `/pxl reserves` | Reserves |
| `/pxl loot` | Awards, roll history, +1s and sync |
| `/pxl trades` | Tonight's hand-overs: who won what, whether it reached them, and anything that needs a look |
| `/pxl bags` | Trade timers: a small pop-out of loot in your bags, its 2-hour timer and what's still to roll |
| `/pxl settings` | Settings |
| `/pxl missing` | Post in raid who hasn't reserved yet |
| `/pxl minimap` | Hide or show the minimap button |

---

## FAQ

**Does it work with group loot or need-before-greed?**
No. It's built around master loot.

**Who can change the rules?**
Only the master looter, while actually master looter in a group. Officers and raiders see the rules read only, and every change is logged and shared with the group.

**Can I use different rules from Pineapple Express?**
Partly. Reserves per player, the weeks cap, win caps, roll buttons and their `/roll` numbers are all settings. The weighted roll formula and the roll order are part of the system.

**Is there a website?**
Yes, optional and self-hosted: raiders look up their reserves, weeks and wins, and officers sync it with the addon. See the GitHub page.

**Which game version?**
WoW Forever (client 1.60).

---

## Credits and source

- Source code: https://github.com/spyhunt3d-cyber/PineappleExpressLoot
- LibDeflate by Haoqian He (zlib licence), LibStub (public domain).
- BiS data from WoWSims (MIT licence). OneForAll BiS lists are read only if you have that addon installed.
- Fonts: Inter and Plus Jakarta Sans (SIL Open Font License).

Made with love by Pineapple Express. It's always 4:20 somewhere.
