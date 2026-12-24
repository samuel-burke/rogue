# Rogue's own look: branch `cloud/own-look` (Dec 24, 2026)

Samuel, 10:10 AM: "Parts of the game still feel/look very robloxly. I don't want that feel." and "I think the bocky characters are fine." He named "The silo computer in the office. The missing chunk of road". After the first pictures: "Silo console looks much better." and "Map too."

On top of `cloud/hunt-only` (f9b32a0). **Never run in Studio. No OK to publish, and nothing was uploaded.** Checks here: 787 pass on the old map, on the wide map, and on the wide map with pretend models. Both places build. The file to open is `Rogue own look.rbxl`.

**Paused by Samuel on Dec 24, 12:03 PM, and handed to Claude Code. Start with `docs/OWN_LOOK.md`: what is done, half done and next.**

## What changed, and its off switch

| What | Where | Off |
|---|---|---|
| Own standing, walk, run, jump and landing | `GaitPose`, `Gait` | `Gait.ENABLED` |
| Mouse turns the view on foot and in the cars, small centre dot, pointer comes back for anything to click (left Alt frees it) | `Pointer`, `View` | `Pointer.MOUSE_LOOK` |
| Dark red edges in place of Roblox's health bar | `Hurt` | `Hurt.ENABLED` |
| A body falls over whole, fade to black, fade in | `FallPose`, `Fallen` (client and server) | `FallPose.ENABLED` |
| Roblox's nine body sounds are silent, own jump, landing, ladder, water | `BodySounds`, `WorldSounds` | |
| Own loading screen | `src/first/Loading.client.luau` | delete it |
| Narrow quiet chat, no speech bubbles, no player list | `ChatLook` | |
| SILOS is a launch console with two key cabinets, and every desk has real looking screens | `SystemsDecor`, `StationScreens` | |
| The gaps in the road are a blown bridge with a steel army ramp. The jump and the unseen wedge are the same | `BrokenRoad`, `SortieSites`, `LaunchSite` | |
| Houses, cars, trees and signs | `Country` | |
| Mountains and one far city in place of the ring of blocks, own sky and clouds | `World`, `NightSky` in the project files | |
| Rock down the river banks, dark asphalt, real materials on plain plastic | `Land.banks`, `Surfaces` | `Surfaces.ENABLED` |

The big wall keeps the letters and look he picked (`Kit.WALL`). Roblox's own button at the top left cannot be removed.

## Play this, on PC, sound on

**First**

1. **Press Play with nothing set.** Black, ROGUE, a thin line, then the menu with its crew. No flash of the bare room. No red errors.
2. **Frame rate** in the hall, on the main street, at the river and at the plant. Outside there are about 1,600 more parts than on `cloud/hunt-only` (6,400 against 4,850), so this is the first thing to measure. If it is slow, start with the pines and houses in `Country`.
3. **Walk, run, jump, stairs, a ladder.** Feet stay on the floor and do not slide. Turning on the spot looks natural. Hold Space.
4. **Mouse look,** third and first person. Smooth, right speed. Open and leave a mini game: the pointer comes at once and goes again. Then Esc, `/`, F9, Alt+Tab, M for the crew box. Nobody may ever be stuck without a pointer.

**The two he named**

5. **The SILOS desk:** calm, then in a strike (`Strike` = `Keys`): the lamps go red and both keys turn when EON has it.
6. **The gap west of town, the one by the dish station and the blown bridge to the plant.** Take each jump at full boost. Nothing you can see may touch the car. The ramp lies flat when it is down, and the torn ends only show on the plant bridge once it is blown.

**Being hurt**

7. Get shot from the left, the right and behind. Is the side clear, is one hit visible, is it still playable when nearly dead? In daylight and in the dark hall.
8. Die standing, running, in a jump, on stairs, in the car as driver and passenger, and holding a gun or the core. The body stays whole and does not sink or snap, the picture is black before you come back, and things drop as before.
9. Two players: watch the other one die, walk and drive over the body.

**The world**

10. **Horizon and sky** from the roof and the main street, at dawn, noon and dusk (`DaySky`) and at night. Clouds: too heavy, too bright at night? The far city should sit in haze. Tune `CITY_AWAY`, `RIDGES` and `Clouds` in `World.luau`.
11. **River banks:** rock slopes, no lumps above the ground.
12. **Road and metal surfaces** at night: does any beam or kerb shine too much?
13. **Jump, landing, ladder and water sounds,** and none of Roblox's under them.
14. **Win and lose a day** (`HuntSkip`): no cheer, dance or wave after a win.
15. **Orbit on the last night** (`HuntNight`): the pointer is there to press and hold a satellite row.
16. **Chat with two players:** readable, out of the way, no bubbles.

**On a phone** (later): buttons still there, the red edges do not hide them.

## Waiting on his yes

- **Upload** of 11 models for the country (`assets/country/country.glb`, key `RogueCountry`): pines, dead tree, three parked cars, windows, doors, roof unit, boulder. Without them the versions made of parts show, which is what the pictures are.
- **Publishing.**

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
| New, goes out for one plug | 46% | 46% | 59% | 58% |
| New, waits for two | 15% | 33% | 48% | 31% |
| New, waits for all three | 2% | 0% | 11% | 1% |
| Used to it, one or two | 96 to 99% | 100% | 99 to 100% | 100% |
| Used to it, waits for three | 76% | 89% | 98% | 92% |
| Good | 99 to 100% | 100% | 100% | 100% |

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
