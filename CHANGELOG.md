# Changelog

## 1.0.39 (December 2026)

- **+2, +3 and up called out right:** raid chat said "+1" for everyone with a plus, even a player on +2. It now gives the real number, like "Rolling with a plus: Form (+2 armor)". The Roll window's "+N from" line under a player shows it too.

## 1.0.38 (December 2026)

- **Scroll bars you can drag:** in the What's New window and on the Loot Rules and FAQ pages, drag the scroll bar or click anywhere on it to jump there. Before, only the mouse wheel scrolled.

## 1.0.37 (December 2026)

- **Main spec with a +1 now goes before off spec.** The roll order is Reserve > Main spec > Main spec with a +1 > Off spec > Biome > Off spec with a +1 > Transmog. Before, a main spec +1 waited behind off spec too.
- The roll window, the raiders' popup, the suggested winner and the Loot Rules page all use the new order. It applies by itself: there's nothing to change in Settings.

## 1.0.36 (December 2026)

- **See where a +1 comes from:** in the Roll window, anyone rolling with a +1 has a line under their name with the item that gave it to them, what they won it as and the date. A +1 added by hand says so. Hover the line for the full list.

## 1.0.35 (December 2026)

- **Raids run with Gargul:** in a pug whose master looter uses Gargul, its rolls open in this addon's window, with that raid's buttons, ranges and note. Click one and it does a normal /roll, which Gargul counts. You also see who reserved the item (once the raid shares its Softres list), who won it tonight, and a "You won" toast. None of it touches the guild's awards, +1s or reserves.
- It stays out of the way if you run Gargul yourself. Gargul's multi-item gold auctions and its Gargul Master Loot mode still need Gargul; you get a message if a raid uses them.
- **Trades in chat:** raid or party chat hears who traded what to whom, gold included, and who enchanted what for whom. By default that's every trade while you're master looter, and enchants always. Change it in Settings > General, or tick the box on the trade window for just one trade.
- **Alt+Click is for the master looter only.** For everyone else it does nothing, and it never opens a roll for gear you're wearing.

## 1.0.34 (December 2026)

- **Two of the same item, one roll:** when a boss drops two (or more), roll once and the top 2 win one each. After the first Award the window stays open with the next highest roll lined up, so you press Award again for the second copy.
- **Copies** in the Roll window is filled in for you, from the open loot window and the loot in your bags that still has a trade timer. Change it before or during the roll.
- Everyone who is in line for a copy is marked in gold, and the roll window and raid chat say "2x". Raiders need this version to see "2x" in their roll window; older versions can still roll.
- **Finish** ends a roll with copies left over. The awards you made stay.
- **Re-roll** after the first award rolls only for the copies that are left.

## 1.0.33 (December 2026)

- **The raid week now resets on Tuesday at 14:00 UTC** (9 AM Eastern, 10 AM during daylight saving time). It used to be Monday at 00:00 UTC, which is Sunday evening in the US. Wins, +1s and reserves all follow it, and updating in the middle of a week changes nothing.
- **Officers:** import the next raid's reserves after the reset. Before it, they replace the current week's.
- The Loot Rules page shows the reset in your own time, and "Week of" shows the day the raid week started.

## 1.0.32 (December 2026)

- **/dn** opens the main window too, the same as /pel, /420 and /pxl.

## 1.0.31 (December 2026)

- **/pel and /420** open the main window too, the same as /pxl. They take the same extras, such as /pel roll.
- **Sort almost any list:** click a column heading to sort by it, for example by date, player, item or boss. Click it again to turn the order around. A small arrow shows which one is in use, and each list remembers it.
- **Where it works:** Distribution (All Awards, Totals, Roll History, Plus Ones, Versions), Raid Drops > Up Next, Reserves (By Player, By Item, Roster), Trades > Tradable Now and Prio > Manual.
- **Last Wins** has "Sort by" buttons: by player name, or whoever won something most recently on top.
- **Plus Ones:** rows stay put while you click - and +, so a second click can't land on somebody else.

## 1.0.30 (December 2026)

No new files this time, so a /reload is enough. Works alongside 1.0.29 in the same raid, but everyone should update.

Most of this is by Mattyd221 (Zipperz).

- **Master looter, if you win, press Award:** when you win your own roll, the roll window opens with a gold "YOU WON THIS! Press Award to record it" bar, plus a message on your screen. The next roll waits until you award, cancel or re-roll. Before, a win you didn't record was lost when the next roll started.
- **Rolls survive a /reload:** a roll in progress is still there for the master looter afterwards, for up to 30 minutes.
- **Roll window spacing:** the roll and its range have their own columns, so long transmog rolls such as 316 (69-420) stay on one line.
- **"Not answered" is right again:** raiders who had already rolled or passed could still be listed, because the game sometimes gives only their first name. Fixed for the master looter's "Waiting to roll" list too.
- **Raid Drops, right boss:** loot is matched to its boss by the corpse it came from, for every Hyjal Summit and Barrow Deeps boss. It no longer ends up under Trash.
- **Raid Drops, Up next:** items the master looter won, and items traded without an award, no longer get stuck there. Lockouts shows "Traded to X, no award" for those.
- **Item names and loot timers:** two parts of the addon shared a hidden tooltip, which could mix up item names and trade timers. Fixed, and wrong names saved earlier are cleared once.
- **Trades:** two trades right after each other are both recorded, and giving back loot you were holding no longer shows as a mismatch.
- **Who can edit in a group:** only the master looter can record awards or change prio, BiS lists, classes and specs, so the raid's data can't split into different copies.
- **Importing reserves:** the master looter does it in a group. If the group has no master looter, an officer can. The raid gets them once that officer is set as master looter.
- **Live sharing:** a new master looter's addon checks for newer officer data before sending. Damaged updates are refused, and officers get an "Accept ML's copy" button when an older copy was blocked.
- **Fixing old awards:** changing or removing an award from an earlier week gives the reserve weeks back and uses the new winner's, without touching this week's +1s.
- **Renaming a player** now also updates their old rolls, waiting trades and past wins.
- **Combat:** the main window no longer causes blocked-action errors. Master loot can't be handed out while you're in combat: press Award again afterwards.

## 1.0.29 (December 2026)

Restart the game fully after this update. A /reload isn't enough, because it adds a new file.

Most of this is by Mattyd221 (Zipperz).

- **Crash recovery:** if the master looter crashes and comes back with older loot data, the addon notices that an officer has a newer copy and waits instead of overwriting the raid. Distribution > Export & Sync then offers to recover the officer's copy or send yours anyway.
- **Awards reach the raid faster,** about half a second after an award, a removed award or a finished trade, so less is lost if someone disconnects.
- **Undo goes back three updates** instead of one.
- **Raid version check:** Distribution > Versions, or /pxl version, shows who is on which version. For officers and the master looter.
- **Your roll is locked in:** once you've rolled, the choice you made counts. You can still pass.
- **Names that start the same:** two characters such as "John Doe" and "John Smith" are no longer mixed up in rolls, trades or awards.
- **Old awards:** removing or changing an award from an earlier week no longer touches this week's +1s.
- **Raid week:** the week now changes at midnight UTC on Monday, the same as the website. That's Sunday evening in US time zones.
- **Combat:** fixes for blocked-action errors from keybindings, the options window and trades.
- **Less work in the background:** windows that are closed no longer redraw.
- **Website and import:** reserves, raid weeks and removed awards are now compared too, so they can be brought in either direction.

## 1.0.28 (December 2026)

- **Start Roll button:** Alt+Click now opens the roll window with the item ready. Nothing is announced until you press Start Roll. Clicking an item in Loot timers does the same. You can pick the time there too, or give the item to someone without a roll.
- **Raid warning on every roll:** if the master looter has no lead or assist, everyone's addon shows it on screen instead. Everyone in the raid needs this version for that.
- **Who's wearing what:** the master looter's roll window shows what each player wears in that slot. Hover it for the tooltip.
- **Waiting to roll:** the roll window lists who hasn't answered yet.
- **Won before:** a roll shows who already won that item and when, for the master looter and on everyone's popup.
- **Past winners from the website:** Distribution > Export & Sync has "Add past winners only". It adds who won what and changes nothing else.
- **Changing a winner:** in Distribution > All Awards, click the winner's name and pick someone else. Right-click works in Loot timers. The date is kept, and an item still waiting to be traded goes to the new winner.
- **Award keys:** Settings > Keybindings has a key for awarding to the winner, and one for giving an item to a player you choose in Settings > Master looter. Where it can't be undone, it asks for a second press.
- **Loot timers:** the window stays open until you close it, also after a /reload. The list scrolls, and the corner changes its width and height.
- **Items you can't use:** Settings > General has "Show it for items I can't use" if you want the roll window for those too.
- **Exporting is easy to find:** an Export button in All Awards, "Export wins" in the minimap menu, and /pxl export. Every officer can export, in a group or not, and past raids are included.
- **Website import:** an officer outside a group can bring website changes in too. In a group it's still the master looter only.

## 1.0.27 (December 2026)

Restart the game fully after this update. A /reload isn't enough, because it adds a new file.

- **Raid Drops**, by Mattyd221: a new page everyone can open. Lockouts keeps every tracked raid drop by raid and boss, with who won it, a search box and a day filter.
- **What gets tracked:** epics and reserved items, from raid bosses, raid trash and world bosses. The master looter can add blues and greens, leave out trash or turn it off in Settings > Master looter.
- **Changing master looter mid-raid:** the drop list carries over to the new master looter, and nothing is counted twice.
- **Up next:** Raid Drops also lists what dropped and hasn't been given out yet, with your reserve weeks. Click an item to copy its name or Wowhead link, so you can sim it before the roll. Shift+Click links it in chat.
- **Biome button:** for an item that's an upgrade in certain biomes. It ranks right after OS (/roll 50) and counts as off spec, so a win gives you the off spec +1. The master looter can change or remove it in Settings > Roll.
- **TMog** now rolls 69-420 instead of 320-420. If you set your own range, it stays.
- **+1 in raid chat:** when someone rolls with a +1 that applies to that roll, the master looter's addon says so. You can turn it off in Settings > Announcements.
- **Award messages** name the button when it isn't MS, OS or TMog, such as "Biome, counts as OS".
- **Auto-loot waits for combat to end:** loot opened while the master looter is in combat isn't handed out automatically, to avoid blocked action errors.
- **Loot Rules and FAQ** cover the Biome button, the new TMog roll and Raid Drops.

## 1.0.26 (December 2026)

- **Rogues and one-handed axes, druids and polearms:** both can use these in WoW Forever, but PEL still went by the old Classic rules and treated them as unusable. Their rolls now work like any other weapon they can use.
- Every other class weapon and armor rule, and the built-in BiS list, was checked against the game's own data and is correct.

## 1.0.25 (December 2026)

Fixes by Mattyd221. Thank you!

- **Trades > Mismatches:** items you accept, record or dismiss no longer come back a few minutes later. A master looter who isn't an officer can now sort them out too.
- **Escape closes every window:** Settings, Reserves, Distribution and the other separate windows now close with Escape instead of opening the game menu.
- **Roll window for raiders:** the master looter's Roll window is no longer in the raider menu, where it always said no roll was running. The roll popup works as before.
- **Who can start rolls:** in a group, your addon only accepts rolls and drop alerts from the master looter, the party or raid leader, raid assistants and guild officers. If someone from another guild runs rolls without being master looter, give them raid assist.
- **Test roles:** `/pxl test role officer` no longer works in a group, and joining a group clears it.

## 1.0.24 (December 2026)

- **Error on hidden chat fixed:** the game sometimes hides chat lines from addons, even in a city. PEL threw an error on each one, for example during a trade. Those lines are now skipped, and PEL only looks at system messages while a roll is going on.
- If a roll is running while chat is hidden, the master looter gets a message that some rolls may be missing.

## 1.0.23 (December 2026)

New options for everyone in Settings > General:

- **Hide items I can't use:** no roll window for armor or weapons your class can't use, items for other classes, or items above your level. You pass automatically so nobody waits for you. Items you reserved or listed always show.
- **Close after roll:** the window closes as soon as you pick, even while others are still rolling. `/pxl popup` brings it back, for example to pass after all.
- **Show the roll window** and **Show everyone's rolls:** turn off the window, or only the live roll list for a smaller one.
- **Tell me when one drops:** a chat message and an on-screen alert when an item you reserved or listed is on the corpse. The master looter needs this version too.
- **Sound when one is rolled:** plays when a roll starts for an item you reserved or listed.
- **Auto roll:** a new Auto Roll tab with your own item list. Choose for each item: just tell me, Reserve, MS, OS, Transmog or Pass. It only rolls for you when you turn it on. `/pxl autoroll` opens it.

## 1.0.22 (December 2026)

- **Minimap button drawers:** the minimap button now goes into the button bag of Leatrix Plus and other addons that collect LibDBIcon buttons. Its position and hidden setting carry over.

## 1.0.21 (December 2026)

- Fixed: Reserves > Import kept using the export from the last Check. Pasting an updated Softres.it export and clicking Import said "No changes" until you pressed Cancel and imported again. Import now always reads what's in the box.
- Import no longer says new players were added "as Dabber" (ranks were removed).

## 1.0.20 (December 2026)

- Distribution > All Awards: new "Clear all..." button (click twice to confirm). It removes every award: win counts drop back down and weeks used by reserve wins come back. Plus ones set by hand stay. The awards stay in the log marked removed, so it's audited. Same rule as Add award: the master looter, or an officer outside a group.

## 1.0.19 (December 2026)

- Reserve weeks (Reserves > Roster > Edit) can now be changed by officers outside a group too, the same rule as editing awards and plus ones. Before, only the master looter could, so the weeks rows were hidden after the raid.

## 1.0.18 (December 2026)

- New: a What's New window. After an update it opens once (out of combat) and lists what changed since the version you last played. Type `/pxl news` to see it again, or turn it off with "Show after updates" in the window.

## 1.0.17 (December 2026)

- Wins and plus ones now count per raid week and reset by themselves when a new week starts (Monday). Reserve weeks carry over and are never reset. The first time, this week's awards are counted again so older weeks stop counting. It never resets in the middle of a raid.
- Reset all and the per-player Reset on Distribution > Plus Ones clear wins only. They no longer use up reserve weeks or clear this week's reserves.
- Loot Rules and FAQ: plus ones and the 2 reserve wins are per raid week; reserve weeks carry over.

## 1.0.16 (December 2026)

- Reserve wins cap at 2 for the tier: after a raider's 2nd reserve win the Reserve button no longer shows, and they roll MS like everyone else until officers reset. A Reserve that doesn't count (cap reached, or not in prio) now rolls plain MS 1-100 instead of the weighted range.
- Loot Rules and FAQ follow the guild's loot rules: only reserve from bosses your team has killed, weeks only count on this week's reserves, weeks are kept on every item you've reserved, after a win you can swap to any reserve the following week, alternates reserve in 1 signup a week, shields and off-hands count as armor. New FAQ entries: why a weighted roll, missing the deadline, off spec reserves, the 2-win limit, alternates, suggesting improvements.

## 1.0.15 (December 2026)

- Roll numbers: OS is now /roll 69 and transmog is /roll 320-420. Roll buttons can roll a range (type 320-420 in Settings > Roll); a plain /roll 320-420 counts as transmog. Saved buttons still on the old 99 / 98 move to the new numbers once.
- Off spec +1: after 1 off spec win, a player rolls off spec after everyone else (after main spec +1 players too). Main spec rolls aren't affected; transmog never counts. New "+1 off spec" column on Distribution > Plus Ones, "OS wins" in Settings > Distribution, and "+1 off spec" in award and !plusone messages.
- Roll popup: every choice button now has the same size, fonts, hover, press and chosen look. Your pick shows gold; buttons you can't pick are dimmed. Reserve shows its range and weeks underneath like the others. Casing fixed (Loot Roll, Can't Use).
- Loot Rules and FAQ updated: off spec +1, the new /roll numbers, "after 2 reserve wins it's MS > OS > +1", and clicking a button locks you in (Pass only).
- Raiders need this version: older versions roll OS 1-99 and transmog 1-98, which no longer count.

## 1.0.14 (December 2026)

- New: a Loot Rules section in the menu, for everyone. The Loot Rules tab explains how loot works, the roll order, the roll buttons, soft reserves, reserve roll ranges and plus ones, using the guild's current settings. The FAQ tab answers common questions. Both pages wrap to the window and scroll.
- Tab names now capitalise every word (Roll History, All Awards, Master Looter, By Player, and so on).
- Roll History: the Winner column moved left and the Date column is wider, so the date is no longer cut off.
- Loot timers: a full bar now means 4 hours, the trade window on Forever (it was 2 hours, so bars stayed full for the first 2 hours).

## 1.0.13 (December 2026)

- Fixed: Loot timers ignored the hours left and only counted minutes. The game writes "1 hr 59 min", and the addon only understood "hour". It now reads hour, hr and h.

## 1.0.12 (December 2026)

- Fixed: after rolling Reserve on a 1-week reserve (1-100), you could switch to MS, which also rolls 1-100. Once you've rolled with a choice you're now locked to it. You can still Pass, and go back to that same choice.

## 1.0.11 (December 2026)

- Reserves > Roster: the master looter can change how many weeks a player has on each reserved item. Use - and + on the player's Edit card. This week's reserves are listed first, then older items that still have weeks, with the roll range each gives. Changes save straight away and are logged. Weeks already used by a win stay in history.
- Settings > Roll is hidden for raiders. Officers see it, but only the master looter can change it.
- Whispering !sr now replies with clickable item links instead of item IDs, even for items the game hasn't loaded yet.

## 1.0.10 (December 2026)

- Raiders now see the Roll, Reserves, Distribution and Profiles settings tabs, plus Prio while prio is on. Guild rules stay locked for anyone but the master looter. Announcements and Master looter stay hidden, since they only matter while you're master looter.
- Distribution > All awards: "Everyone" is now "All". It shows one row per player with a column for each win type (Reserve, MS, OS, TM, DE) and a total. Reserve, MS, OS, TM and the new DE filter still list every award.
- Officers are now the top three guild ranks: guild master, Officer and the rank below Officer.
- Roll buttons can only be changed by the master looter, like the other guild rules. Everyone else sees the buttons in use, locked.
- Settings > Keybindings: Roll tools (close roll, re-roll, announce) only show for the master looter.

## 1.0.9 (December 2026)

- Fixed: "Bags.lua:85: attempt to call a nil value" errors and an empty Loot timers window. This client only offers the newer item-info call, so the addon now falls back to it everywhere. Items the game hasn't loaded yet still count as blue or purple from their link colour.
- Fixed: the Disenchanter setting only saved when you pressed Enter. It now saves when you click away too, an empty box clears it, and chat confirms the change.
- The DE button refuses when your disenchanter isn't in the group, instead of logging the item to them.

## 1.0.8 (December 2026)

- The main window's title bar shows the addon version (for example v1.0.8), small and grey after the name.

## 1.0.7 (December 2026)

- Game panels (character window, spellbook, talents and others) now open over the Pineapple Express Loot windows. The PXL windows come back on top when you click inside one, close the panel, or open a PXL window again. The raider roll popup still stays on top.

## 1.0.6 (December 2026)

- Roll window: new DE button. One click gives the item to the disenchanter set in Settings > Master looter (the same person @DE means in auto-loot rules), by master loot or trade, and closes the roll. It's logged as Disenchant: no win, no +1, no reserve weeks used, and announced as "[item] goes to Name to disenchant."

## 1.0.5 (December 2026)

- Settings > Master looter: "If the target can't take the item" is now a dropdown (Keep it, Ask me, Leave it). The old buttons didn't show the choice after a click.

## 1.0.4 (December 2026)

- The master looter's Roll window countdown bar now moves smoothly, like the raider roll popup, instead of in one-second steps.

## 1.0.3 (December 2026)

- Roll countdown bars (roll popup and Roll window) are green, so they no longer blend into the gold border.
- Window borders stay at least one screen pixel wide, so they don't disappear on a scaled-down window.
## 1.0.2 (December 2026)

- Options > AddOns now lists Pineapple Express Loot, with a button that opens the window.
- New Settings > General tab (everyone): show or hide the minimap button.
- The gold border now runs around the whole of every window.
- The guild-rules note only shows on Settings pages that have guild rules.
## 1.0.1 (December 2026)

- Roll buttons are now your own: change them in Settings > Roll any time. The master looter's set is the one the raid rolls with, and a tag shows which set is in use.
- Roster editing (Reserves > Roster): add players, rename them, change their class, remove someone who left the guild, or clear the roster. Awards stay in the log.
- Bags is now called Loot timers (`/pxl timers`; `/pxl bags` still works).
- Minimap button is collected by minimap button bags such as EllesmereUI's.

## 1.0.0 (December 2026)

The first public release of Pineapple Express Loot: the Pineapple Express loot system for master-loot raids on WoW Forever (client 1.60).

### Reserves and weeks
- Import soft reserves from Softres.it (paste the export, or fetch by raid id on the website).
- 2 reserves per raider by default (configurable).
- Weeks are counted per raider, per item, per raid week, and carry over through skipped weeks and swaps.
- Weighted Reserve roll by weeks: 1–100, 20–120, 50–150, 90–190, 140–240, 200–300 (6 weeks cap).
- Re-importing the same week replaces that week's reserves; importing the same list twice changes nothing.
- A win spends that item's weeks. History is never deleted.

### Rolls
- Roll popup for every raider: the item, what you wear in that slot, your choices, and a live roll list grouped in the order the loot will go.
- Reserve button only on items you reserved, showing your weighted range.
- Configurable roll buttons: name, `/roll` number, what a win counts as (MS, OS or Transmog) and rank order. Up to 6, plus Reserve and Pass.
- Optional BiS button that ranks above main spec and counts as a main spec win.
- Raiders without the addon can roll with the `/roll` number from the raid message.
- Change your choice to Pass any time, or to another choice before you roll.
- Players whose class can't use the item are set aside, not ranked.
- Master looter Roll window: suggested winner, range check on every roll, one-click overrides (logged), Award, re-roll, close and cancel.
- Award by master loot or by trade, with the "You won" toast for the winner.
- Start a roll with Alt+Click in your bags or the loot window.

### Win caps
- 1 main spec armor win and 1 main spec weapon or trinket win before a +1. A +1 raider rolls behind everyone, off spec included.
- 2 reserve wins. Off spec and transmog are unlimited.
- Officers reset +1s and weeks when they choose, for one raider or everyone.
- Prio stages are available but off by default.

### Distribution
- Award log, last wins and +1s for everyone to read.
- Roll history: every roll made on an awarded item, not just the winner's.
- Master looter edits awards and +1s during the raid; officers can fix them afterwards, outside a group.

### Trades
- Loot timers pop-out: tradable loot in your bags with its 2-hour timer, what's still to roll, and what's awarded but not handed over. One click posts what's left to roll in raid chat.
- Trades window: tonight's hand-overs as a timeline, from drop to award to trade, including items the winner passes on.
- Trade window fills itself with the right item; completed trades are detected, manual ones included.
- Mismatches: trades nobody was awarded, and awards never handed over, for officers to accept or dismiss.

### Sharing and sync
- Live sharing: the master looter's data reaches everyone in the group automatically.
- Officers merge it part by part; anything they changed themselves is kept, with undo.
- Export string (`PXL1:`) for the companion website and for officers, with a review of every difference before importing.

### Raid chat and whispers
- Roll start, countdown and award announcements, listing every `/roll` number.
- Boss loot announcements with who reserved each item.
- `!sr` and `!plusone` whispers to the master looter.
- `/pxl missing` posts who hasn't reserved yet.

### Interface
- Compact dark-and-gold window with a section menu; roles decide what each raider sees.
- Only the master looter changes guild rules; every change is logged and shared.
- Minimap button: round pixel badge with a count of loot still to roll, a quick menu on click, the main window on right-click, and drag to move. `/pxl minimap` hides it.
- Addon list icon.
- Keybindings for every window and roll action, settings profiles, a scale grip and Escape-to-close on every window.
- Correct item quality colours, even for items the game hasn't loaded yet.

### Also included
- Auto-loot rules for the loot window.
- BiS lists from WoWSims data (bundled), and OneForAll lists if you have that addon.
- Optional self-hosted companion website for raiders and officers (see `web/`).
