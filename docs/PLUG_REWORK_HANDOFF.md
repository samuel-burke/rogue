# Handoff: finding and freeing the plugs (paused by Samuel, Dec 24, 2026)

Branch `cloud/plug-fights`. **This commit is unfinished work, saved as it stood.** It builds with Rojo, but it has never run in Studio, one test file no longer loads, and nothing is balanced. The last finished version is `52c76fa` (three fights on the rack, each won by holding E). No OK to publish, nothing uploaded.

What he asked for, Dec 24:

- "Finding and getting plugs needs to be hard and different each time. Not just holding e"
- On hands, eyes and voice: "I don't like the idea of hands eye voice." Then he picked Strike, Radar and Comms.
- "Eon continues to move around the map and hide in different data centers computers etc." Branch `cloud/eon-moves` has that. The boxes here must also work in small places.

## Written

| File | What it is |
|---|---|
| `src/shared/PlugNames.luau` | The one table of names, colours, tips and lines |
| `src/shared/PlugHide.luau` | Rules for the boxes: spots, traps, three trails, levels, the bag that stops repeats |
| `src/shared/PlugWays.luau` | Rules for the seven ways to open a box, every number at the top |
| `src/server/PlugBoxes.luau` | Builds the boxes and locks, feeds the rules. Replaces `PlugFights.luau` |
| `src/client/PlugFx.luau` | Rewritten: cable pulses, bolts, arms, light, cable lamps, doors, noises |

`PlugRules.luau` and `PlugFights.luau` are gone. `Nest`, `Sortie`, `NestRules` and `SortieHud` use the new files.

**Finding.** The plugs leave the racks. Boxes stand about the ground, at other spots each trip. One press opens a box. A trap costs 12 health and calls a guard. When a plug comes out, EON moves the others. The trail is one of three: light pulses along the cables to real boxes, a small drone that visits real boxes, or a fuse to shoot that puts out every lamp but the real ones.

**Freeing.** Nothing is held. The last step is one press, "Take it".

| Way | What the crew does |
|---|---|
| Bolts | Shoot them in the order they lit up |
| Tow | Run a hook to the car, drive off hard, tear the door off |
| Crossfire | Get a drone to aim at you in front of the door, step aside |
| Liar | Cut the live cable while a voice lies about which it is |
| Arms | Shoot two arms while they strike, until both hang |
| Light | Press every switch without being seen by the light |
| Battery | Carry a full battery to the lock, most are flat |

A way does not come back until all that fit the place have been used. After 100 seconds a lock opens by itself, so nobody is stuck.

## The renaming

- Done in code: ids are `STRIKE`, `RADAR`, `COMMS` in `src`, tests and tools. The wall, the racks, the box signs, EON's lines and the "gone for good" line read `PlugNames.luau`.
- The trip out was called STRIKE on the screen. It now says RAID, so it is not mixed up with the plug.
- Other branches: after merging, run `sh tools/rename_plugs.sh` once. It changes ids, not comments or docs.
- Not done: `docs/HUNT_DAY.md`, `docs/PLUG_FIGHTS.md`, and comments in `PlugPose.luau`, `tests_pure/hunt_day.spec.luau`, `tests_pure/plugs.spec.luau`, `tools/simulate_plugs.luau` and `tools/preview/plugs.luau`. The Arms, Light and Liar locks fit Strike, Radar and Comms, but any plug can get any lock.

## Half done

- **`tests_pure/plugs.spec.luau` does not load.** It still tests the deleted `PlugRules.luau`. The new rules, server and screen have no tests of their own, so no lock has been played to the end by a test.
- **Other tests:** the last full run on the old map, without that file, was 688 passed and 5 failed. Four want the old words: `nest` and `hunt_hud` and two in `hunt_sortie` ("STRIKE" is now "RAID", and "FIND A PLUG" hides within 46 studs). The fifth, "plugs already gone are dark" in `hunt_sortie`, fails because `support/puller.luau` puts a plug in a box even if it is already gone. The wide map was not run after the rework.
- **`tests_pure/support/puller.luau`** ends a lock by its 100 second limit. It does not play it.
- **`tools/simulate_plugs.luau` and `tools/preview/plugs.luau`** still use the old files and do not run.
- **`tools/simulate_hunt.luau`** still uses the old fights' times. So nobody knows how often new players win now.
- **No pictures** of the new ways. The three pictures and the `.rbxl` handed over earlier show `52c76fa`.
- `docs/PLUG_FIGHTS.md` describes `52c76fa`, not this.

## Next

1. Fix the five tests, rewrite `plugs.spec.luau` for the new files, run both maps (`ROGUE_WIDE=1` too).
2. Play it in Studio. On Workspace, `PlugWay` ("Tow" and so on), `PlugTrail` ("Cables", "Courier", "Blackout") and `PlugLevel` (1 to 5, Studio only) pick what comes up. Look first at the rope on the car, whether boxes find free ground at all three places, and whether a drone's shot reaches the door in Crossfire.
3. Rewrite the two simulators and tune. Target, from before the plug fights: new players who go for one plug at a time won 46, 46, 59 and 58% of whole games, alone and in crews of two, three and four. With `52c76fa` it was 34, 31, 42 and 31%.
4. Draw a picture of each trail and each way for Samuel.
5. Join with `cloud/hideouts` and `cloud/eon-moves`.

## For the branches that join it

- Same as before: `Nest.offer(nest, isOn, isQuiet)`, `Nest.pull`, `Nest.call`, `nest.fury`, `hooks.onPull`.
- Changed: `Nest.fighting` also gives back where the box is. `Nest.build` takes a `site` as a last argument (`PlugHide.Site`: spots, room, whether a car or open sky is there). A small room passes its own. New: `Nest.newGame()`, `hooks.car`.
- The boxes go up the first time `Nest.offer` is on, so a convoy must have stopped by then.
- With `isQuiet` on, only trails and ways that need no shot come up. That is for the sneak.
- The hold's blast screen stands before the racks, where there are no plugs any more. It needs another job there.
