<p align="center"><img src="docs/logo.png" alt="Pineapple Express Loot" width="200"></p>

# Pineapple Express Loot

A loot system for the guild **Pineapple Express** on **WoW Forever** (client 1.60, `## Interface: 16001`).
It runs soft reserves, weighted rolls, awards, plus ones and trades in game. An optional companion
website lets raiders look up their reserves and wins; the addon works fully without it.

Hobby project, built for one guild's rules. It works with master loot only.

## What's in this repo

| Folder | What it is |
|---|---|
| `addon/PineappleExpressLoot/` | The WoW addon. This is what you install. |
| `web/` | Optional companion website (Node 22 + SQLite, runs in Docker). Not needed to use the addon. See [web/README.md](web/README.md). |
| `tools/` | Offline test suite and a headless UI renderer, used to develop the addon without the game. |
| `docs/` | Command list and logo. |

## Install

1. Download the `PineappleExpressLoot-v…zip` file from the [latest release](https://github.com/spyhunt3d-cyber/PineappleExpressLoot/releases/latest).
2. Extract it into `World of Warcraft\_forever_\Interface\AddOns\`. You should end up with
   `AddOns\PineappleExpressLoot\PineappleExpressLoot.toc`.
3. Start the game (or restart it fully if it was running; a `/reload` won't load a new addon) and
   make sure Pineapple Express Loot is enabled in the AddOns list.
4. Type `/pel`, click the minimap button, or open Options > AddOns > Pineapple Express Loot.

Everyone in the raid should run the same version: the roll popup, the roll buttons and live
sharing all talk to each other over addon messages.

## Features

### Rolls
- The master looter Alt+Clicks an item in bags or the loot window, or clicks it in Loot timers. It opens
  ready in the Roll window, and nothing is announced until they press **Start Roll**. From there the
  item can also go to someone without a roll.
- Every raider with the addon gets a **popup** with the item, what they wear in that slot, who has won
  it before, and one button per choice.
- A **raid warning** goes out when a roll starts. If the master looter has no lead or assist, each
  raider's addon shows it on screen instead.
- **Roll buttons are configurable** (Settings > Roll): name, `/roll` number, and whether a win
  counts as MS, OS or Transmog. The list order is the rank order. Defaults are MS (`/roll 100`),
  OS (`/roll 69`), Biome (`/roll 50`) and TMog (`/roll 69-420`). An optional **BiS** button ranks above
  MS and counts as an MS win. Up to 6 buttons, plus Reserve and Pass.
- **Biome** is for an item that's an upgrade in certain biomes. It ranks right after OS and counts as
  an off spec win.
- **Raiders without the addon** can still roll: the number they type tells the addon what they
  chose.
- A **live roll list** shows everyone's choice and roll, grouped and ordered the way the loot is
  decided, so raiders can see where they stand.
- **Two or more of the same item**: one roll, and the top players win one each. **Copies** is filled in
  from the loot window and your bags. Award hands out the first copy, then lines up the next highest
  roll. **Finish** ends the roll with copies left over.
- **Raids run with Gargul**: a raider without Gargul gets its rolls in this addon's window, with that
  raid's buttons and ranges. It only listens, and guild data isn't touched. Off if Gargul is running.
- **Trades in chat**: who traded what to whom, and who enchanted what. While you're master looter, for
  every trade, or never (Settings > General), with a tick box on the trade window.
- If the **master looter wins**, the Roll window opens with a gold bar asking them to press Award. The
  next roll waits until the win is awarded, cancelled or re-rolled.
- A roll in progress **survives a `/reload`** by the master looter, for up to 30 minutes.
- The master looter's **Roll window** suggests the winner and shows what each player wears in that slot
  and who hasn't rolled yet. Anyone with a +1 has the item it came from under their name. They can pick someone else (logged as an override), and award by master
  loot or by trade. The winner gets the game's "You won" toast.
- **+1 in raid chat**: when someone rolls with a +1 that applies to that roll, the addon says so.
- **Personal options** (Settings > General and Auto roll): show or hide rolls for items you can't use, drop
  alerts and sounds, and a list of items to roll on by themselves.

### Raid Drops
- **Up next**: what dropped and hasn't been given out yet. Click an item to copy its name or Wowhead
  link and sim it before the roll.
- **Lockouts**: every tracked raid drop by raid and boss, with who won it. Everyone can see it. The boss
  comes from the corpse the item was looted from.
- Tracks epics and reserved items by default, recorded when the master looter opens the loot. Blues
  and greens can be added in Settings > Master looter.

### Reserves and weeks
- Imports soft reserves from **Softres.it** (the master looter in a group, or an officer while the group has none). Re-importing the same week replaces that week's
  reserves, and importing the same list twice changes nothing.
- **Weeks** are counted per player, per item, per raid week. They carry over through skipped weeks
  and swaps. A win spends that item's weeks, but the history is kept.
- **Weighted reserve roll**: n weeks (capped at 6) gives a bonus of 5n(n+1) − 10, so the ranges are
  1–100, 20–120, 50–150, 90–190, 140–240 and 200–300. The **Reserve** button appears only for
  players who reserved that item.

### Loot rules ("Pineapple Style")
- Roll order: Reserve > (BiS) > MS > MS with a +1 > OS > Biome > OS or Biome with a +1 > TMog. Prio stages exist but are switched off by default
  (Settings > Roll > Use prio).
- Caps per raid week: 1 main spec armor win and 1 main spec weapon or trinket win, then the player
  has a **+1** and waits behind everyone else on MS, ahead of OS, for that kind of item. After 1 off spec
  win (OS or Biome) they roll off spec behind everyone else. 2 reserve wins. Transmog is unlimited.
- Wins and +1s reset every raid week, on Tuesday at 14:00 UTC (9 AM Eastern in winter, 10 AM in summer).
  Reserve weeks carry over. Import a raid's reserves after the reset, not before it.
- Only the master looter (the real one, in a group) can change guild rules. Every change is
  logged and shared with the group.

### Distribution and trades
- Award log with roll history for every item (every roll, not just the winner's), last wins and
  plus ones.
- **Sorting**: click a column heading to sort by date, player, item and more, and click again to reverse
  it. Works in Distribution, Up next, Reserves and Tradable now. Last wins sorts by name or newest win.
- In a group, only the master looter can record or change awards. Outside a group, officers can.
- **Trades**: awarded items queue for trade, the trade window fills itself, and completed trades
  are detected, including manual ones and items passed on by the winner.
- **Loot timers**: a compact window listing tradable loot with its trade time left (up to 4 hours),
  items still to roll first, then items awarded but not traded yet. It stays open, scrolls, and
  can be any width and height.
- **Fixing an award**: click the winner's name in All Awards and pick someone else.
- **Award keys**: award to the winner, or give an item to a player you chose, from a keybinding.
- **Won before**: every roll shows who already won that item, from the award log and from past
  winners added from the website.

### Sharing data
- **Live sharing**: the master looter's data streams to everyone in the group (compressed, paced to
  stay under the client's addon message limits). Officers merge it; raiders mirror it.
- **Crash recovery**: a master looter who comes back with older data doesn't overwrite the raid. They
  can recover an officer's newer copy, or choose to send their own.
- **Export string** (`PXL1:`) for the website and for officers, with a diff and conflict review on
  import. Any officer can export at any time (`/pxl export`). Importing is the master looter, or an
  officer outside a group.

### Other
- Boss loot announcements to raid chat, `!sr` and `!plusone` whispers to the master looter.
- Auto-loot rules (paused while the master looter is in combat), keybindings, settings profiles, and a resize grip on every window.
- BiS lists from WoWSims data (bundled) and OneForAll (read at runtime if you have it installed).

## Commands

`/pel` (or `/420`, `/dn`, `/pxl`, `/pl`) opens the window. See [docs/PXL-commands.txt](docs/PXL-commands.txt) for the full
list.

| Command | What it does |
|---|---|
| `/pel`, `/420`, `/dn`, `/pxl` or `/pl` | Open or close the window. The commands below work with any of them |
| `/pxl roll` | Roll window |
| `/pxl popup` | Bring back the current roll's popup after it closed |
| `/pxl autoroll` | Your auto roll list |
| `/pxl reserves` | Reserves |
| `/pxl loot` | Distribution (awards, roll history, plus ones) |
| `/pxl export` | Copy wins, reserve weeks and roster for the website (officers) |
| `/pxl trades` | Trades |
| `/pxl timers` | Loot timers: loot in your bags with its trade time left |
| `/pxl settings` | Settings |
| `/pxl missing` | Post in raid who hasn't reserved yet |
| `/pxl minimap` | Hide or show the minimap button |
| `/pxl version` | Your version; for officers in a group, a raid version check |
| `/pxl news` | What's new in each version |

Raiders can whisper the master looter `!sr` (their reserves and weeks) or `!plusone`.

## Website (optional)

You don't need the website to use the addon. It's for guilds that want a page outside the game.

Raiders look up their reserves, weeks and wins with no sign-in. Officers sign in with Discord to
import Softres.it reserves, sync with the addon's export string, and see the change history.
There is also an Armory page that reads WoW Forever characters from the Battle.net API.

Setup, configuration and Docker instructions are in [web/README.md](web/README.md).
Copy `web/.env.example` to `web/.env` and fill it in; never commit `.env`.

## Development

The addon is Lua 5.1 (no `goto`, no `//`). Everything under `tools/` runs outside the game.

```sh
cd tools
lua -e "unpack=table.unpack" pel_test.lua      # full test suite (Lua 5.4); last line: "N passed, 0 failed"
luajit -bl ../addon/PineappleExpressLoot/Roll.lua > /dev/null   # Lua 5.1 syntax check
lua -e "unpack=table.unpack" scen.lua "prefs/Roll"             # build a screen in the simulator...
python render.py /tmp/scr.json out.png 220,80,1160,740         # ...and render it (Playwright + Chromium)
```

`sim.lua` stubs the WoW API so the real addon code runs headless. `scen.lua` sets up sample data
for a screen, and `render.py` draws it to a PNG. Special scenes include `popup`, `popup/bis`,
`rollpop/x`, `rollbtn/x` and `bagpop/x`.

Website tests: `cd web && npm test`.

## Credits

- **[Mattyd221](https://github.com/Mattyd221)** (Zipperz): collaborator. Raid Drops and its boss names, the Trades > Mismatches
  fixes, the version check, crash recovery and data safety, and the checks on who can start rolls.
- [LibDeflate](https://github.com/SafeteeWoW/LibDeflate) by Haoqian He, zlib licence
  (`Libs/LibDeflate/LICENSE.txt`).
- LibStub, public domain.
- BiS data from [WoWSims](https://github.com/wowsims), MIT licence (`LICENSE-WoWSims.txt`).
- Fonts: Inter and Plus Jakarta Sans, SIL Open Font License 1.1 (`Fonts/OFL-*.txt`).
- OneForAll BiS data belongs to its author: the addon reads it at runtime and does not include it.

## License

The addon and website code are under the [MIT License](LICENSE). The bundled fonts, libraries and
BiS data keep their own licences, listed above and in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
