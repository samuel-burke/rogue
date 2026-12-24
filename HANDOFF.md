# PAUSED, unfinished: the plugs, branch `cloud/plug-fights` (Dec 24, 2026)

Samuel paused this and handed it to Claude Code. The newest commit is work in progress. What is done, what is broken and what comes next: `docs/PLUG_REWORK_HANDOFF.md`. The section below is about the finished version before it, `52c76fa`.

---

# The fight for each plug: branch `cloud/plug-fights` (Dec 24, 2026)

From `cloud/hunt-only` f9b32a0, everything below included. A plug is no longer a button held for a second: HANDS swings two arms at you, EYES sweeps a light that calls guards, VOICE lies about which cable to cut. Rules, numbers, what to try in Studio and how another hideout uses it: `docs/PLUG_FIGHTS.md`.

**Never run in Studio. Nothing uploaded. Samuel has given no OK to publish it.** Two more branches change the same trip: EON learning, and hideouts that play differently. The hideouts one joins all three.

---

# Rogue is the hunt: branch `cloud/hunt-only` (Dec 24, 2026)

Samuel, 9:21 AM: "The hunt version is already feeling better. We can just remove the old game and the whole new game is hunt version."

START now plays a whole game of hunting days. The old game's code, screens, films, sounds and tests are out, not hidden. **The last commit with the old game is `b98c2ce` on `cloud/next`.**

**Never run in Studio. Nobody has seen, heard or felt any of this in Roblox. Samuel has given no OK to publish it.** His "Publish it now" was for `b98c2ce`. Nothing was uploaded and nothing needs to be.

In here: `cloud/next` (b98c2ce), the large base with its new mini game rules (`mac/bigger-base`, d5c8dae) and the big wall (`cloud/board`, 2c73f7d). The large base and the wide map are both **on**. Off: `Config.BiggerBase` = false in `src/shared/Config.luau`, and `WideMap` on Workspace.

Checks here: 707 pass on the wide map and on the old one, and both places build. They play whole games on the real server with every screen on, in a pretend Roblox. They also play the two Studio tests, apart from what needs a real screen or prompt.

## A game

1. The opening film, command's briefing, one easy console.
2. **Hunting days.** Three won: the rocket has fuel, guidance and keys. Two lost: EON has the base. Day 1 is always THE HUNT. The others come once each, in any order:
   - **DEAD AIR:** the line is cut. No trace until two people mend it from two places.
   - **IT KEEPS MOVING:** once found, EON packs up and goes after a while.
   - **IT COMES TO YOU:** it breaks into the base: garage door, flood, fuel cell, cable, fan, eye.
3. Between days: the night film, a rest with a reward after a win, the morning film.
4. **The last night.** One copy of EON is left, in one of five satellites. Some fly, some hold the base. Each alarm beaten at home rules one satellite out. The ship shuts one off. Two wrong, or nobody aboard: the main switch in the server room.
5. One of six endings, and the card with GO AGAIN.

## Play this, on PC, sound on

On Workspace, before Play: `Hunt` = true skips the menu. `HuntKind` = `First`, `Silence`, `Runner` or `Siege` skips the opening and picks the next day. `HuntNight` = true goes straight to the last night.
While it runs: `HuntSkip` = `Win` or `Lose` ends a day (`Copy`, `Switch`, `Gone` or `Base` the last night), `HuntTrace` = 4, 8 or 12 dots, `HuntCall` = `True` or `Fake`, `HuntBase` = 1 to 100, `Strike` = a mini game's name (`None` clears them).

**First, does it run**

1. **Play with nothing set.** No red errors. How long until the menu, and the frame rate in the hall, the basement, the garage and the town? Large base and wide map together have never been measured.
2. **START, alone, as a new player.** One button, and it opens the hunt. Film, briefing, the easy console, day 1. Is it ever unclear what to do next?
3. **The large base.** An alarm in the basement or upstairs: the marker leads to the next door, stairs or pole, never through the floor. Is there time to get there? The clocks allow for a run of 4 to 6 seconds.
4. **The hall.** The big wall reads well from the door, the low table is there only during a day, and nothing flickers. The space where the DIRECTORY screen hung is empty now.

**Then each day once** (`HuntKind`)

5. **`Silence`:** the wall says NO LINE, NO TRACE. The two mending places are easy to find. Alone: does one person manage both ends?
6. **`Runner`:** the warning before it moves, on the wall and in words. `HuntTrace` = 4, then wait.
7. **`Siege`:** each of the six troubles, by `Hazard` on Workspace. A fire only ever comes after a bomb or a power surge.
8. **Night, rest and morning** (`HuntSkip`): the films show the right thing, the rocket has one more part after each win, systems EON holds are still held in the morning.
9. **Two lost days:** straight to OVERRUN, or THE LAST WAR if the crew believed two or more fake calls.

**The last night** (`HuntNight` = true)

10. **Get to the rocket.** The markers lead to the lift. The count is 100 seconds: enough from the basement?
11. **In orbit.** The ship's screen shows five satellites with the ruled out ones struck through. Shut the right one. Then again with two wrong ones: the ship comes home and the main switch in the server room lights up. Hold it for three seconds.
12. **The endings:** `Copy` is SHUT DOWN, or TRAPPED if somebody carries the blank drive. `Switch` is BLACKOUT. `Gone` is IT LET YOU WIN, which counts as lost. `Base` is OVERRUN.
13. **The card at the end,** then GO AGAIN. The second game starts clean: no parts on the rocket, no held systems.

**Two players**

14. `StudioTestService:ExecuteMultiplayerTestAsync(2, "TwoPlayers")` and, with `Menu` = true on Workspace, `(2, "Crews")`, on a build of `test.project.json`. Both are rewritten for the hunt. The games for two, the flood and the two keys have only been tried by the old version of the test.
15. By hand: one drives out, one stays. Is there enough for the one at home? On the last night, one up and one down.

**On a phone** (later, PC comes first): the sidearm always in slot 2, no extra flashlight buttons.

## Samuel's to judge

- Is a whole game too long? The simulator says 17 to 34 minutes.
- Is a lost day fair? Do the four days feel different enough?
- By ear: the last night's music is what the finale had.

## Numbers to tune

All at the top of `src/shared/HuntDay.luau`, `LastNight.luau` and `Campaign.luau`. `lune run tools/simulate_hunt 2` plays them in about 15 seconds. What it says now, whole games won:

| | alone | 2 | 3 | 4 |
|---|---|---|---|---|
| New, goes out for one plug | 34% | 31% | 42% | 31% |
| New, waits for two | 12% | 13% | 37% | 10% |
| New, waits for all three | 2% | 0% | 2% | 0% |
| Used to it, one or two | 96 to 99% | 99 to 100% | 100% | 98 to 100% |
| Used to it, waits for three | 77% | 86% | 96% | 80% |
| Good | 100% | 99 to 100% | 100% | 100% |

(With the plug fights. Before them the first row was 46, 46, 59 and 58%. Here one person always pulls alone, so with a friend along it is better than this.)

- The players are guesses, so read it for the shape.
- EON eases off a crew that keeps losing alarms and speeds up on one that keeps winning (`HuntDay.pace`). Before that, four new players won 2% of games.
- **Still weak:** good players always win and are quickest when they wait. The harder steps on the menu are for them. New players who wait for all three nearly always lose.

## Not in the game any more

- **Rounds:** the case at the table, the plant trip, cutting the cables, the trap, duties, errands, command's to-do notes.
- **20 mini games** that no hunting day uses. Twelve are left: Breakers, Valves, Lockout, Radar, Firewall, Isolate, Manifest, Pressure, and for two Keys, ValvesTwo, RadarTwo, IsolateTwo. Samuel was told, and that he can have any of them back.
- **Papers and logs** with the story in them. The four storylines still pick the last line of each ending.
- **The DIRECTORY screen** in the hall.

Kept: all eight storyboards, the three day scenes, the eight crew members, bomber and spy, items, flashlight, sidearm, shotgun, doors, small props, ranks, the menu and crews.

## Older notes

`docs/OLD_HANDOFFS.md`: sound lists, model uploads, numbers for guns and driving. Not to play from.
