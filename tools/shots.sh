mkdir -p /tmp/shots
while IFS='|' read -r name screen crop; do
  texlua scen.lua "$screen" 2>/tmp/shots/$name.err && python3 render.py /tmp/scr.json /tmp/shots/$name.png ${crop:-220,80,1160,740} || echo "FAIL $name"; head -c 300 /tmp/shots/$name.err
done <<'LIST'
roll|rollsession/x
rollidle|roll/Roll order
byplayer|reserves/By player
byitem|reserves/By item
roster|reserves/Roster
import|reserves/Import
bis|prio/BiS
manual|prio/Manual
lastwins|dist/Last wins
allawards|dist/All awards
plusones|dist/Plus ones
sync|dist/Sync
tonight|trades/Tonight
tradable|trades/Tradable now
mismatch|trades/Mismatches
bags|bags/Bags
auto|auto/Rules
setroll|prefs/Roll
setres|prefs/Reserves
setdist|prefs/Distribution
setprio|prefs/Prio
setann|prefs/Announcements
setml|prefs/Master looter
setkeys|prefs/Keybindings
setprof|prefs/Profiles
setprofimp|profimport/x
popup|popup|400,0,800,900
LIST
