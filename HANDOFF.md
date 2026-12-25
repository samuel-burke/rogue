# All three changes to the strikes: branch `cloud/hideouts` (Dec 24, 2026)

**Paused by Samuel at 12:03 PM and handed to Claude Code. What is joined, half done and next: `docs/HIDEOUTS_HANDOFF.md`.**

Samuel, 10:52 AM: "Is this just too easy and repeatable to win the day that way?" 10:59 AM: "Do all three." On top of `cloud/hunt-only` f9b32a0, and all in here now:

1. **EON fights for each plug** (`cloud/plug-fights` 52c76fa): `docs/PLUG_FIGHTS.md`. **Being replaced.** Samuel, 11:41 AM: "I don't like the idea of hands eye voice." 11:43 AM: "Finding and getting plugs needs to be hard and different each time. Not just holding e." The new ones come on `cloud/plug-fights`.
2. **EON learns** (`cloud/eon-learns` c74bc8c): `docs/EON_LEARNS.md`.
3. **Three hideouts, three missions**: `docs/HUNT_DAY.md`. On the wide map only.
4. **And how seriously it takes a crew** (`src/shared/Nerve.luau`, `docs/HUNT_DAY.md`), so that the difficulty lands on those who are good at it.

**Never run in Studio. Nobody has seen, heard or felt any of this in Roblox. No OK to publish.** Nothing was uploaded and nothing needs to be.

**Play this, on PC, sound on.** On Workspace, before Play: `Hunt` = true and `HuntPlace` = `GUIDANCE` (sneak), `KEYS` (hold) or `FUEL` (convoy). While it runs: `HuntTrace` = 4, 8 or 12 dots finds EON, then drive out.

1. **Holding on to a plug while jumping and stepping aside.** Does Roblox keep the button held through a jump, and 4 studs to the side? If not, raise `PlugRules.REACH`. The rest of that list is in `docs/PLUG_FIGHTS.md`.
2. **Convoy, alone.** Everything hangs on physics here. The trucks keep to their lane and do not shake or tip. Drive at the hauler's wheels: does a hit feel like a hit, does the car bounce off, not climb it or stick? Two hits and it rolls to a stand, the side falls open, the machine is inside, and there is room to fight for the plugs.
3. **Convoy, let it go.** Stay behind it for 72 seconds (84 alone): it drives off, and home hears why.
4. **Sneak, alone.** Take the road round, stop short, walk in behind the walls. Can you see where the light is and where it goes next? Does a second and a half in it feel fair? A plug takes a while now: is it fun to let go, hide and come back, or only a nuisance?
5. **Sneak, loud.** Jump the river instead, or shoot out a lamp. Everything wakes: is it clear why?
6. **Hold, alone.** The breaker, 18 seconds in the yard, the screen drops, one plug, the screen comes up. Is the yard's edge clear without a ring on the ground? Can you find the drone that sits on the breaker?
7. **A blocked road and the convoy:** `HuntHabits` = `JUMP JUMP`, then `ROUND ROUND`, with `HuntPlace` = `FUEL`. The other way leads to it, and home again. At the station with the bridge blocked, a jump and the brakes do not wake it.
8. **The rest of what it learns:** the list in `docs/EON_LEARNS.md`.
9. **Two players:** one drives, one shoots the wheels. One carries out of the station while the other stands guard. Two in the yard.
10. **Frame rate** beside the convoy, and at the station with three lamps on.

**Samuel's to judge:** which of the three missions he likes least, whether the convoy is fair alone, whether it is fair that a day gets shorter after a clean win, and the sound of the lamps and trucks, which are made from recordings he already has.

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

10. **Get to the rocket.** The markers lead to the lift. The count is 90 seconds: enough from the basement?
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
