# Old hand-over notes, up to Dec 24, 2026

What was written for each branch before the hunt became the whole game. Kept for what they say about sound, models, numbers and uploads. **Do not play from these lists.** The one list to play is in `HANDOFF.md`. Anything here about cases, the plant, the finale, duties, errands, `SkipTo` or `SkipCase` is about the old game, which is gone.

---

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

---

# The big wall: branch `cloud/board` (Dec 24, 2026)

Samuel: "I hate the look of the information board." Clutter, "Whole thing.", "And location." Of two looks he first said "The table", then "Maybe wall". This is the wall. On top of `cloud/next` (b98c2ce). 844 tests pass on the new map and on the old one, and both places build. **Never run in Studio, nobody has seen it in Roblox. He has given no OK to publish it.** No uploads.

- **Gone:** the board over the table (`CommandRoom.HuntBoard`), and during a hunt the five bars, the world, the clock and the wave on the wall.
- **There now:** the map wall is a survey map of the country, with EON's place and the road to it in red. The trace is on top, what EON still has on the left, the word and the names on the right.
- **The table** with a screen stood in front of the wall. During a hunt a low one of parts takes its place.
- **Files:** `client/HuntWall.luau` (looks), `shared/HuntMap.luau` (the map's numbers, all from `MapPlan.luau`), `server/HuntTable.luau`, `HuntHud.startWall`, `MapWall.huntPage`.

## Play this, on PC (`Hunt` = true)

1. **No red errors.** From the door: is the wall sharp, bright enough and readable? From POWER, AVIATION, RELAY and FUSES too?
2. **The map.** Lines, water, roads and roofs in the right places, nothing drawn over the words. Does the wall come up without a hitch? It draws about 200 thin lines once, at the start of the first hunt.
3. **`HuntTrace` = 4 on Workspace:** the place flashes and turns red with its road, the name on a red tag, and it says 1 PLUG IN REACH. Then 9. If it is STATION, do the rockets of SILOS hide its tag from the door?
4. **The trace** loses a dot: it is red for a second.
5. **`HuntCall` = "Fake":** the card says "Check the big wall." Can you compare word, name and place before the time is up?
6. **Pull a plug:** it is struck out on the left. After the core is home the trace has fewer, wider dots.
7. **The table:** low, with nothing sticking up, solid, and the old one is back after the hunt. Nothing flickers on its glass.
8. **START,** the normal game: wall, table and its screen are as before. A film on the wall shows over the map.
9. **The large base** (`Config.BiggerBase`): the wall and the table are in the same place.

To see it without Studio: `tools/preview/board.luau`.

---

# The next version, all joined: branch `cloud/next` (Dec 24, 2026)

The new guns (`cloud/guns`), driving (`cloud/driving`) and map (`cloud/map`), on top of version 12 and what was waiting here already: the props, the hunt's sound and the fixes. **Never run in Studio. Nobody has felt, seen or heard it. Samuel has given no OK to publish any of it, and none to upload the pine tree.**

- **The new map is on:** `WideMap` = true in the Workspace attributes of `default.project.json` and `test.project.json`. **To turn it off,** delete that line in both, or untick `WideMap` on Workspace in Studio before Play. The guns and the driving work on the old map too.
- **The large base is off** (`Config.BiggerBase`). The tests pass with it on as well, with the new map and without.
- **Tests:** 836 pass in each of six setups: old map and new, each without the 50 models and with them, and the large base with the models and with the new map. Both places build.

## Play this, on PC, sound on (`Hunt` = true)

`Rogue next.rbxl` starts on the hunting day. `HuntTrace` (a number, on Workspace) fills the trace at once.

1. **It starts.** No red errors. How long does Play take, and what is the frame rate at the garage, in the town and in the forest? The map adds about 4,800 parts.
2. **The gun in the hall.** The sidearm's number takes it out: both hands on it, and the mouse turns the view. Right click aims. Ten taps at a wall, then hold it. The number again, and the pointer is back.
3. **The shotgun** from the rack left of the garage. It goes on the back, is pumped after each shot, and loads shell by shell.
4. **Drive out.** Squat, wider view, wheels on the ground. Drift with S in a fast turn, boost with Shift, C looks back. The camera is Roblox's own again when you get out.
5. **DEPOT by the jump:** down the main street, off the ramp with the boost, and there is ground to land on. Get out: is the mouse free, then the gun's?
6. **The fight.** Guards about 17 studs off, never overhead. A hit in the red eye makes one give up, a wall hides you, and firing over it shows your head for a moment. Fair alone? Still tense? Then once with the shotgun: too easy?
7. **Home with the core.** Drones on the car: a drift or a hop throws them off, a near miss fills the boost.
8. **PLANT by the tunnel,** and home the same way. The drones should come in behind the car, stay inside the walls, and strike again outside. Does the hill come through the roof?
9. **Two players.** The passenger clicks to draw and right clicks to aim, at 120 and on the boost: does the view stay with the car, and do shots land? The driver never gets a gun.
10. **On a phone,** Samuel: "Mobile still has the extra flashlight buttons, and pistol should show up in inventory at all times." LIGHT, PUT AWAY and TAKE OUT are gone: a tap on the slot does all three. The round buttons left are RUN, DROP (not for the flashlight or the sidearm, which stay yours), PUT DOWN and SIP. The sidearm is in slot 2 in the hall, outside, as driver, as passenger and in a new body. In a car the bar is smaller and sits over GET OUT: clear of the pedals? The gun: tap the slot, tap FIRE, hold FIRE to aim closer (new, too much zoom?), slide the thumb to turn. It loads by itself when empty, and after two quiet seconds. The slot goes red when a drone is near.
11. **START,** the normal game: one alarm, one run for a rocket part, one bomber in the yard, one morning film.
12. **By ear:** guns, motor, tyres, wind, crashes, the mugs and the radio. All were picked by title. Nothing louder than the alarm.

The longer lists are below: guns, driving, map, then what was here before. What clashed is settled: `Foley.luau`, `Nest.luau`, `rooms.py`, two tests and this file.

**New in the joining:** `MapPlan.through` and `Sortie.luau` take the drones through the tunnel and over the mill bridge. Before, they would have flown through the hill and dropped charges through the roof.

---

# The guns: branch `cloud/guns` (Dec 24, 2026)

Samuel: "Let's also work on the guns and driving experience." On top of `cloud/next` (c62dd84) and version 12 (40dd6c7). 787 tests pass, with the 50 models and without them, and both places build. **Never run in Studio. Nobody has felt it, seen it or heard it. He has given no OK to publish it.** No new uploads: both guns are made of parts.

**What was weak:** the mouse was a loose pointer, so you could not turn and shoot at once. No aiming. The gun was only there while a drone was near, and not at all in first person. A hit was a small X. Guards hung nearly overhead, and a wall hid you fully while you fired over it.

| Gun | For | Where |
|---|---|---|
| **Sidearm** | Reach and a steady hand. 16 shots, a tap is quicker than holding. The red eye counts double | On everybody's belt, right hip |
| **Shotgun** | Close up. Two blasts bring a guard down, and any near one stops its aim. 6 shells, slow, nothing past 62 studs | Two on the rack left of the garage as you go out |

## Play this, on PC, sound on (`Hunt` = true)

1. **No red errors.** The belt shows the flashlight and the sidearm. Press the sidearm's number: it comes off the hip into both hands, and the mouse now turns the view. The number again puts it back, and the pointer is loose again. The pointer also comes back in panels, the menu, the chat and scenes.
2. **Arms and hands,** from the front, the side and behind: hands on the grip, the barrel along the view, nothing through the chest, also while walking. If the arms hang down, `Moves.luau` writes them after `Sidearm.luau`.
3. **Right click** aims over the shoulder. Is that quick enough, and is the right distance from the back? In first person it goes down the sights: the green dot in the middle.
4. **Feel.** Ten taps at a wall, then hold it. Does the view kick and come back? Taps land together, a long burst opens up. Flash, hole and dust, brass on the floor. R loads.
5. **Shotgun** from the rack: it goes on the back. Pumped after each shot, shells one by one, and a shot in between works.
6. **A strike with the sidearm.** Guards about 17 studs off, never overhead. A body hit swings its line off you for a moment, a hit in the red eye makes it give up. White mark for a hit, amber for the eye, red when it falls. Does it feel fair alone? Is there suspense left?
7. **Behind a wall** it cannot see you. Fire over the top and it sees your head for 0.8 seconds. Does that read, or feel like cheating?
8. **The same strike with the shotgun,** walking up on them. Too easy?
9. **From the car,** as a passenger: click draws, right click aims, the gun goes away after 5 seconds and the mouse is loose again.
10. **A bomber in the yard:** its bomb is the weak spot. A spy: its eye.
11. **By ear.** Every sound was picked by its title. Is it one shot per file, at the right loudness? If a gun sounds wrong, `GunSound.luau` has the old silenced shots as `Soft`.
12. **START,** the normal game, once. Then two players: does the other one see the gun, the flash and the recoil, and hear the shot from afar?

## Numbers to tune

- `src/shared/Gunplay.luau`, `GUNS`: gap, kick, spread, reload, view when aimed. `ASSIST`: the help, 1.3 degrees for a mouse. `BLAST`.
- `src/shared/NestRules.luau`: `FOLLOW`, `LOCK`, `FLINCH`, `JOLT`, `PEEK`, `hits`, and `RING`, `LOW`, `TALL` for where they hang.
- `src/shared/GunPose.luau`: where the hands and the gun are.
- `src/client/GunSound.luau` and the last lines about guns in `Foley.luau`: ids and loudness.

`lune run tools/simulate_fight` plays pretend fights in a second. Standing in the open with the sidearm, a first timer beats two guards 9 times in 10, three about 4 in 10 and five never. Somebody who plays shooters beats them all in 6 to 15 seconds. With the shotgun even a first timer nearly always wins. It is a guess: it knows no walls and no fear.

---

# Driving: the car and the truck, branch `cloud/driving` (Dec 24, 2026)

Samuel: "Let's also work on the guns and driving experience." and "I don't know if the wheels turn on the truck." On top of `cloud/next` (c62dd84). What changed and every number: `docs/DRIVING.md`. All tests pass, with the 50 models and without them, and both places build (770 tests). **Never run in Studio, nobody has driven it, nothing heard. He has given no OK to publish it.**

## Play this, on PC, sound on (`Hunt` = true)

1. **No red errors.** FOUND IT, get in the car. The key help shows on the first two drives and then never again. The camera is behind the car at once, and is Roblox's own again when you get out, die, or a scene starts.
2. **Out of the yard.** W, then Shift. Does it squat, does the view widen, do the wheels sit on the ground and not in it?
3. **Drift.** Fast, turn, tap S. The tail steps out, dust and tyre marks (do they lie flat?), the thin line at the bottom fills.
4. **The three trenches,** with and without the boost. A hard landing should shake a little and not bounce. Boosting off a lip flies up to 190 studs: is there always ground there?
5. **A wall,** at a slant and head on. The slant slides along, head on stops with a crash.
6. **C** looks behind, let go and it is back.
7. **The way home** with drones on you. A near miss gives boost. A long drift throws one off. Too easy, too hard?
8. **By ear:** motor, wind, tyres, scrape, crash. Nothing louder than the alarm. Swap whatever sounds wrong (ids at the top of `Foley.luau` and `WorldSounds.luau`).
9. **The truck:** six wheels roll, the front two steer. Cab doors and tailgate open and shut in place. Drive it over the crates.
10. **Two players:** the passenger's view, and from outside: wheels, lean, dust and brake lights on the other one's car.

If one number has to change by feel, start with `TOP`, `BOOST` and `GRAVITY` at the top of `src/shared/CarRide.luau`, and `NEAR`, `FAR` and `LENS` in `src/client/CarCamera.luau`. Then run `lune run tools/simulate_car`, because the map's jumps are laid out by those numbers.

---

# The map: the country around the base, branch `cloud/map` (Dec 24, 2026)

Samuel: "Can you start working on the map?" On top of `cloud/next` (c62dd84) with `hunt-publish` (40dd6c7) merged in. Everything about it is in `docs/MAP.md`. A switch, `Config.WideMap`: off on that branch, on in the joined version. **Never run in Roblox. Samuel has not said yes to publishing it.**

**To play it:** open `Rogue wide map.rbxl` (WideMap and Hunt are set in it), or set both attributes to true on Workspace before Play. `HuntTrace` and `HuntBase` still work.

## Look at this first, on PC

1. **It starts.** No red errors. The hills are there within two or three seconds (`Land.luau` writes them a piece a frame). How long does Play take now, and what is the frame rate at the garage, in the town and in the forest? About 4,800 parts are new. If it is slow: fewer trees (`WOODS` in `MapPlan.luau`), or upload the pine.
2. **From the garage:** can you see the water tower, the dishes, the cooling towers? Is the ring of far towers lost in the haze (`CITY_RADIUS` in `World.luau`), or does it stand too close?
3. **The ground:** does the grass of the launch site match the rest? Do the hills meet the flat ground without a gap or a step? Flicker anywhere on the roads, above all in the bends?
4. **Water:** it should lie about eight studs down in the river, the canal and the lake. Drive in: the car goes back to the side it came from. Walk in: so do you.
5. **DEPOT by the jump** (`HuntTrace` until it is there). Main street, ramp, land, and keep going through the level crossing with the boost. Then on foot from wall to wall to the plugs. Is ten seconds in the open still what kills you, and do the six walls help?
6. **DEPOT by Mill lane:** the bridge, behind the train, through a gap. Do the guards see you behind the racks? Up the ladder: can you shoot from the roof, and be shot?
7. **STATION and PLANT,** both ways each. In the tunnel: does the hill come through the roof or the walls? Can a drone get in?
8. **Home with the core,** once each way. The marker says JUMP, OR GO ROUND.
9. **START** with the map on: one run for a rocket part, the opening and one morning film. Nothing new should stand in a shot.
10. **The truck** over the mill bridge and the dam road.

**Pine tree:** `assets/country/country.glb`, key `RogueCountry`, one model of two meshes. Import, `python3 tools/add_ids.py RogueCountry assets/country/parts.json`, `python3 tools/make_models.py`. It then takes the place of the plain trees by itself. **Only if Samuel says yes to the upload.**

---

# The joined version of the evening before (Dec 23, 2026, about 10:30 PM ET)

`cloud/props`, `cloud/hunt-sound` (92fd131), `cloud/fixes-v9` (3f85a7c) and `hunt-publish` (2c77fcc) in one. `Config.BiggerBase` is `false`. 748 tests pass, with the 50 models and without them, and both places build. **Not played in Studio, nothing heard. Samuel said yes to publishing the hunting day with the 50 models. He has not said yes to the props, the fixes or the sound, so publish nothing from here before he does.**

**What clashed:** only this file. Settled so that the four fit together:

- **Quiet, for the props,** now ends with anything that has the line at the top: an alarm, a fire or drone, NO TELEMETRY, the phone. Same rule on the server and on each screen (`Comforts.isQuiet`).
- **Radio and music are never on together.** Within 36 studs of a radio that is on, the score is silent (`Soundtrack.aside`), and past that the radio is. An alarm turns the radio off and the score is back in under a second. In a cutscene the radio is silent.
- **The props have their own sounds.**

## Play this, on PC, sound on

1. **HUNT EON** (`Hunt` = true). No red errors, no "too many requests" for sounds. The screen: small box, one line at a time, the flashlight in slot 1, no empty slots.
2. **First quiet gap.** Behind WATER: pick up a mug, sip (left click), F for the light and back, put it down (Z). Radio: music with the score gone, voices, off. Sit down, get up. A switch, a locker. Are the sounds small enough?
3. **An alarm** with a mug in hand, seated, radio on, lamps off. All undone at once, no prop prompt left, the line at the top, and the score back. Then the same when the phone rings.
4. **The last 8 seconds** of an alarm: the heartbeat comes up.
5. **FOUND IT, drive out, strike, home.** The music follows you, the guard's whine, clunk and shot can be told apart, "Take the core" only close to it.
6. **START**, the normal game. One alarm shows once: the line at the top from afar, one marker close by. No prop prompt while the line is up. Between rounds the props work.
7. **Two players:** one drives, one stays with the radio on. The driver hears the drive, the other the radio. Each sees and hears the other's sip.
8. The morning with the ten cars: no lamp among them (command in step 8 of the fixes below).

Then, if there is time, the longer lists below: props, fixes, sound, hunting day.

---

# The small things that work: mugs, a radio, chairs, switches, lockers (Dec 23, 2026, about 10:15 PM ET), branch `cloud/props`

Samuel: "it might be cool if almost every prop worked. It didn't need to be useful but like picking up a coffee cup and taking a sip. But this might be goofy." and, at 9:47 PM, "All three" to the list this was on. So: serious, small, no jokes. On top of `cloud/hunt-models` (5e93075) and `hunt-publish` (9c2a8fd). **He has given no OK to publish a version with this in it.** `Config.BiggerBase` is still `false`; with it on, the control room's own chair, radio and mug work too.

711 tests pass (32 new here), both places build. **Nobody has seen or heard it in Studio.** Still pictures were drawn from the parts the server builds, with the real models and a posed crew member.

| Thing | Where | What it does |
|---|---|---|
| Four mugs | two by the coffee urn, one on the POWER desk, one on AVIATION | E picks it up. Left click takes a sip, five to a mug. Z or Backspace puts it down, on a desk if there is one at hand. It takes no slot |
| Coffee urn | on the cupboards behind WATER, left wall | E fills the mug in your hand |
| Field radio | beside the urn | E: music, then voices on short wave, then off. Everybody near it hears it |
| Desk chairs | every desk in the hall | E sits down, walking gets you up |
| Two light switches | left wall, and the front wall by the garage | E: one row of ceiling lamps off or on, for everybody |
| Four lockers | VANCE and LINDQVIST behind WATER, MERCER and an empty one by the garage | E opens and closes them. A coat and boots, a blanket and a picture of hills, a helmet and a bag, nothing |

**Never in the way.** The server says when it is quiet (`Calm` on the round): between rounds, and on a hunting day with no alarm and no phone call. The moment that ends, the prompts go, mugs are put down, everybody stands up, the radio is off and the lamps are on. A prop's prompt also hides while any other prompt is in reach. A mug counts as an empty hand for everything with a use. Nothing new is on the screen but the prompts and, with a mug in hand, "Z  PUT DOWN, CLICK  SIP" in the hint that is already there.

## Play this, PC first (`Hunt` = true, then once without)

1. No red errors. Wait two quiet seconds, walk behind WATER. The prompts come one at a time.
2. **Mug.** Pick it up. Is it the right size, upright, with the handle in the hand? Sip in third person, from the side: the rim should reach the mouth. Six sips, the last says it is empty. Fill it. Put it down on a desk, on the floor, and walk away: it is back in its place after 40 seconds.
3. **Chair.** Do the hips rest on the cushion (`SEAT_TOP` in `src/shared/Comforts.luau`)? Feet through the floor? The camera stays as it was. W gets you up, without a hop onto the desk. Sip while seated.
4. **Radio, by ear.** Music at a table's distance, gone past 36 studs. The score is silent up to there, so the two are never on together. Volumes are at the top of `src/client/Comforts.luau`.
5. **Switches.** Each does its own row, both off is dim but you can still walk.
6. **Lockers.** The door swings without cutting its corner, what is inside is not through the door.
7. **An alarm** with a mug in hand, seated, radio on, lamps off: all of it is undone at once, and the alarm's own prompt is there straight away. Then answer the phone on a hunting day the same way.
8. **Two players:** the other one sees the mug, the sip, the chair, the open locker, the dark row, and hears the radio.
9. The extinguisher by the garage next to the MERCER locker: its prompt wins.

**Joined with `hunt-publish` (9c2a8fd):** the calmer screen, the flashlight in slot 1, four slots, empty ones hidden, F for the light, Backspace to drop. The mug fits in with that: it has no slot, it and the flashlight take each other's place, and nothing but its hint is on the screen. Settled by hand: `ItemsHud.luau` (the hint and the Drop key) and `ItemKinds.luau` (`Slots = 4` and `Models` both stay). **Try:** mug in hand, then F, then pick the mug up again: the beam goes with the light.

**Sounds** come from `cloud/hunt-sound`: `MugSip`, `MugDown`, `MugFill`, `ChairCreak`, `LightSwitch`, `RadioDial` (Foley), `RadioTalk` under the second channel (Pack). Everybody near hears them. What an alarm puts back makes none.

---

# Leftover fixes in the normal game, branch `cloud/fixes-v9` (Dec 23, 2026, about 10:25 PM ET)

Three things from Samuel's play test of version 9 (end of `docs/PLAYTEST_NOTES.md`), for **START**. On top of `cloud/hunt-models` (5e93075), with `hunt-publish` (9c2a8fd) merged in, and the same rule as there: PC first, one thing at a time at the top. **Not seen in Studio. Samuel has not said yes to publishing these.** `Config.BiggerBase` stays `false`.

| What he saw | What it was | What it is now |
|---|---|---|
| "The actions like launch silos seems to show up on the screen twice" | One alarm was in the list, on its marker and in the duty chip, and close by on its button too | Once. The list is gone |
| "It should only show me the nearest one and when I'm close to it" | Every console, fire and drone had a marker of its own, all of them always up | One marker for all of them: the nearest, within 26 studs (a drone 60) |
| "There is a poll in one of the roadsters scenes", "With all the cars" | The dead street lamp at x 140, z 85 stood inside a car of the morning picture Dawn4 | Out of sight while that picture is on |

- **A far alarm** is one short line where the clock was: an arrow that turns to it, the place, the time left, and `+2` for how many more. It is the one this player was sent to, or else the most urgent. What somebody else has in hand is left out. The sound and the red light at the console are as before.
- **The box at the top** is the hunting day's small one: clock and base, and `EON HAS 1/3` only while it holds something. It is away while an alarm's line is up. The day and the steps of an assault are on the wall only.
- **The chip** is away while that line is up, or when what it says has the marker.
- In a crew, somebody with a job of their own (a dead system, supplies) sees another's alarm only in its last 10 seconds.
- The hunting day keeps its own rules: up to three in the line, fires and drones as they were.
- New: `src/client/Nearest.luau` (what is wrong in the rooms), `Sets.clear` (hides what stands in a piece of the road). Tests: `alarms_once.spec.luau`, one more in `days_film.spec.luau`.
- Merge of `hunt-publish`: `ItemKinds.luau` has its four slots and the models' names. `PhaseHud.luau` has one small box for both kinds of day.

## Play this first, on PC

1. START, alone. `Strike` = `Lockout` on Workspace, from the far end of the hall: `SILOS` and its time with an arrow at the top, the clock away, nothing else about it. Does the arrow turn the right way?
2. Walk to it. Within 26 studs the line goes and the marker comes. At the console the button comes, and the marker over it is only the clock. Do the two touch?
3. A second one (`Strike` = `Breakers`) and `Hazard` = `Fire`: still one line and one marker. Stand between two: it must not jump.
4. A mini game, then leave it. Nothing stays behind, and the clock is back once all is quiet.
5. Give SILOS up (hold the button in its mini game): one red note, `NO TELEMETRY`, and nothing else until it is over.
6. Let EON take a system: `EON HAS 1/3` fits in the box, and only its own console says TAKE IT BACK, close by.
7. Two players: a strike for two says both places, then the one that still needs somebody.
8. The morning with the ten cars, from the client command bar in a quiet: `game.ReplicatedStorage.Round:SetAttribute("DayFilm", game.HttpService:JSONEncode({ kind = "Morning", day = 2, id = "test", startsAt = workspace:GetServerTimeNow(), dead = {}, shots = { { picture = "Dawn4", seconds = 6, title = "DAY 3", words = "" }, { picture = "Calm3", seconds = 3, words = "" } } }))`. No lamp among the cars, and it is back in the yard afterwards.
9. HUNT EON for a minute: as it was in `hunt-publish`.
10. A phone later. The tests ran at 750 x 381 as well.

**Ask Samuel:** with an alarm nearly always live, he sees the clock and the base less. Is the wall enough?

---

# Sound for the hunting day, branch `cloud/hunt-sound` (Dec 23, 2026, about 10:21 PM ET)

On top of `cloud/hunt-models` (5e93075) with `hunt-publish` (9c2a8fd, the calm screen) merged in. Samuel asked for sound for the hunt, and then: "We already have so much good music". So **no new music**, only tracks he kept, and new effects for what was silent or borrowed. **Not published, and he has not said yes to publishing it.** Nothing has been heard. Every level is a first guess.

## What to check in Studio, with the sound on

1. `Hunt` = true, then Play. Drive out: the music changes when you leave the yard, again past the trench, again once you carry the core, and to Hero when it is home. Each change should come within about two seconds.
2. Stay home while a second player drives (`test.project.json`): the one at home keeps the base's music.
3. Stand in a guard's line: a whine, then a low clunk, then the shot. **Can you tell them apart with your eyes shut?** That is the warning to take cover.
4. `HuntCall` = `Fake`, then `True`: ring, then a broken-up signal for EON, a heavy switch for command.
5. Pull a plug: creak, power going down, a zap. The machine's hum gets quieter with each.
6. Last 8 seconds of an alarm: the heartbeat comes up. In a normal game too. If it is too much, lower `RACE_SHARE` in `Soundtrack.luau`.
7. Output: are there still "too many requests" lines for sounds at the start? All sounds but short loops now wait in one line (`Loads.luau`, one new file every 0.25 s). Raise `Loads.GAP` if there are.

## Listen to these

Every sound and track below is by Pro Sound Effects or APM Music, in Roblox's own library. **The new ones were picked by title and description only. Nobody has heard them yet.** The number is the asset id, the link its page with a play button.

**Music: nothing new, all tracks he had kept.**

| Where | Track | Listen |
|---|---|---|
| Drive out | Mission Top Secret | [1848109123](https://create.roblox.com/store/asset/1848109123) |
| Drive out | Night Fight 1 | [107651138576223](https://create.roblox.com/store/asset/107651138576223) |
| The strike | The Final Combat | [1839238027](https://create.roblox.com/store/asset/1839238027) |
| The strike | Taiko Thunderstorm (ALT. 1) | [9046674561](https://create.roblox.com/store/asset/9046674561) |
| The strike | Thumped Out (Alternate Version) | [1843034048](https://create.roblox.com/store/asset/1843034048) |
| Escape home | Escape Recursion (a edit 1) | [9044846256](https://create.roblox.com/store/asset/9044846256) |
| Escape home | Beyond Surrender (Underscore Version) | [139561832987558](https://create.roblox.com/store/asset/139561832987558) |
| Escape home | Epic Modern Trailer | [1839498813](https://create.roblox.com/store/asset/1839498813) |

The rest of the day also uses what was there: the base while tracing (the Phase 1 set, then the Phase 4 set once two plugs are ready), EON winning (Doom, when the base is low or the night is nearly over), a core home and a win (Hero), the base gone (Dread), going dark (Uneasy).

**Sounds**

| When | Sound | Listen | |
|---|---|---|---|
| Call rings | German Phone Rings, Constant Ringing 5 | [9114566172](https://create.roblox.com/store/asset/9114566172) | kept already |
| The call was command, and you trusted it | Switch Impact On Flip Up Large Metal 2 | [9119727134](https://create.roblox.com/store/asset/9119727134) | kept already |
| The call was EON | Transmission Breakup, Sonar Or Tracker Tones 3 | [9126138210](https://create.roblox.com/store/asset/9126138210) | new |
| Nobody answered, or you cut off real command | Phones Hang Up Small Group 3 | [9117307194](https://create.roblox.com/store/asset/9117307194) | new |
| The trace moves closer | Spaceship Sonar, Low And High Pitch Tonal Throbs 4 | [9125981410](https://create.roblox.com/store/asset/9125981410) | new |
| The trace slips back | Transmission Breakup, shorter take | [9126138070](https://create.roblox.com/store/asset/9126138070) | new |
| FOUND IT | Spaceship Sonar, Low And High Pitch Tonal Throbs 16 | [9125982245](https://create.roblox.com/store/asset/9125982245) | new |
| The board turns over, a place is crossed out | Relay Clicks 15 | [9118138693](https://create.roblox.com/store/asset/9118138693) | kept already |
| A guard's line follows you | Robot Servo 3 (short whine) | [9118327718](https://create.roblox.com/store/asset/9118327718) | new |
| The same, second take | Robot Servo 2 | [9118365353](https://create.roblox.com/store/asset/9118365353) | new |
| The guard locks on, and fires next | Robot Servo 25 (low clunk) | [9118348761](https://create.roblox.com/store/asset/9118348761) | new |
| The same, second take | Robot Servo 3 (low clunk) | [9118358110](https://create.roblox.com/store/asset/9118358110) | new |
| The guard fires | Lightning Flashes, Quick Electrical Bursts 13 | [9116275998](https://create.roblox.com/store/asset/9116275998) | new |
| The same, second take | Quick Electrical Bursts 21 | [9116276946](https://create.roblox.com/store/asset/9116276946) | new |
| The same, third take | Quick Electrical Bursts 11 | [9116276051](https://create.roblox.com/store/asset/9116276051) | new |
| It misses you | Stun Gun Ricochets 5 | [9119651975](https://create.roblox.com/store/asset/9119651975) | new |
| It hits you | Zaps Sharp Attack 1 | [9120985853](https://create.roblox.com/store/asset/9120985853) | kept already |
| You hit a guard | Robot Debris, Metal Parts 2, short | [9118201324](https://create.roblox.com/store/asset/9118201324) | kept already |
| A guard is smashed | Robot Debris, Metal Parts 2, long | [9118201896](https://create.roblox.com/store/asset/9118201896) | kept already |
| Pulling a plug | Power Down 2 | [9117873333](https://create.roblox.com/store/asset/9117873333) | new |
| Pulling the last plug | Power Down 4 | [9117873396](https://create.roblox.com/store/asset/9117873396) | new |
| EON's machine humming | Command Room Tone, Deep Air Conditioning Hum | [9125446564](https://create.roblox.com/store/asset/9125446564) | new |

Also reused: the win sound when EON goes dark, the power going down when the night is lost, a low sting when EON fools you or the core is lost, the creak of prying while a plug is held, the power coming back when a core is home, and the heartbeat, which now rises in the last 8 seconds before something lands.

**For the small things that work (`cloud/props`)**

| When | Sound | Listen | Name in the code |
|---|---|---|---|
| Sip from a mug | Sip Coffee 1 | [9119159035](https://create.roblox.com/store/asset/9119159035) | `MugSip` |
| Mug set down | Mug Quieter At Tail 8 (on wood, none on steel was found) | [9117037749](https://create.roblox.com/store/asset/9117037749) | `MugDown` |
| Coffee into a mug | Coffee Pot 6 | [9113846674](https://create.roblox.com/store/asset/9113846674) | `MugFill` |
| Sitting down in a chair | Wood Chair Creak 2 | [9120806410](https://create.roblox.com/store/asset/9120806410) | `ChairCreak` |
| The same, second take | Wood Chair Creak 1 | [9120806242](https://create.roblox.com/store/asset/9120806242) | `ChairCreak` |
| Light switch | Wall Light Switch 2 | [9120484518](https://create.roblox.com/store/asset/9120484518) | `LightSwitch` |
| Radio dial | Old Radio, Click On Off Tuning Buzz 1 | [9117158538](https://create.roblox.com/store/asset/9117158538) | `RadioDial` |
| Radio, talking channel | Shortwave Radio Calls 3 (voices, no word can be made out) | [9119106518](https://create.roblox.com/store/asset/9119106518) | `RadioTalk` |

Use them as `Foley.at("MugSip", position)` and so on, and `Pack.loop("RadioTalk", emitter, volume, 1)`. They are not wired to anything on this branch: `Comforts.luau` is on `cloud/props`.

**Where it is:** `HuntMusic.luau` (which list, only rules), `Soundtrack.luau` (Drive, Strike, Escape), `HuntSound.luau` (trace, calls, plugs, ends), the entries under THE HUNTING DAY in `SoundSwap.luau` and `Foley.luau`, the guards in `SortieHud.luau`. `HuntSay` has a new field `cue` that says what the line is about, so the sound does not depend on its words. The hunt's effects are only fetched once a hunting day starts.

**Not found, third search:** a drone sound better than ours, and steps on concrete (the library only has robot steps on concrete). Both stay as they were.

**Checks:** 691 pure tests pass (12 new), with the models and without them. Both places build. selene has nothing new. No type checker in the cloud, so look at the script analysis first.

---

# Version 11: the hunting day and the 50 models, branch `cloud/hunt-models` (Dec 23, 2026, about 10 PM ET)

`cloud/hunt-day` with `cloud/models` (8adbd62, uploaded and seen in Studio) merged in, straight on top of `cbb90f4`. Samuel, 9:37 PM: "Publish it" (the hunting day), 9:42 PM: "The 50 models can be added". **`Config.BiggerBase` stays `false`:** the bigger base comes along as code only, nobody has walked it and he has not said yes to it.

676 tests came over from the two branches and 2 are new. All pass with the models and without them, and both places build. The models were seen in Studio on their own branch ("Uploaded and seen in Studio" below). The two together were played on the Mac on branch `hunt-publish`, see the end of `docs/PLAYTEST_NOTES.md`. That branch has the fixes, the flashlight and the calmer screen: it is merged into `setup/rojo-starter` and live as version 12: **build on `setup/rojo-starter`.**

**How the clashes were settled:** `PhaseHud` is the hunting day's. `WaterRoom` turns clockwise and has the shift. `Crisis.start` skips the areas on a hunting day. The ids are all of both. One fault came from putting them together: the saw horse model stayed behind at the west jump when its block was taken away. Fixed in `SortieSites.luau`, and the cones there go too. No model stands in EON's machine, its walls, the car, the board or the way to any of the three places (`tests_pure/hunt_models.spec.luau`).

## Play this first

1. The hunting day, the 13 steps below, with `Hunt` = true. In it, look at: the pistol in the hand and its flash at the muzzle, the bomber (`HuntTrace` = 8), the west jump clear of the old road block, the street lamps along the road, the drive to all three places.
2. START, one normal assault: card readers and fuse boxes by the doors, the lamps in the water room, the loudspeaker over the garage, a spy (`Hazard = Spy`), the search lamp (`Hazard = Eye`), the plug (`Cable`) and the fan (`Gale`).
3. Pick up, hold, put away and drop the crowbar, screwdriver, key card and repair kit: right size, right way round, also in the hotbar.
4. The frame rate on a phone-sized view, in the yard and on the drive.

## Which models show

- **Now, 24:** RoadLamp, Sawhorse, Loudspeaker, BayLamp, CardReader, FuseBox, Fuse. In the hand: Sidearm, Crowbar, Screwdriver, KeyCard, RepairKit, TrapDrive, Cutters, ExtinguisherNozzle. Only when they come up: BomberDrone, SpyDrone, Searchlight, SearchlightMount, PowerPlug, GaleFan, LeverBox, LoreTablet, LoreRecorder. A hunting day itself has no spy, search lamp, plug, fan, errands or story.
- **Waiting for the bigger base, 26:** CoolantTank, RackBayA, RackBayB, RackBayC, Freezer, AirDuct, CableBox, DoorFrame, PoleBase, ControlDoor, Cupboard, FieldRadio, RelayHousing, MapRoll, Mug, FlushLamp, TowerMast, TowerDeck, DishDrive, WarnBeacon, MastLamp, ControlBoard, KeyBox, RadioHut, PersonGate, MastCabinet.

---

# The hunting day (Dec 24, 2026), branch `cloud/hunt-day`

Samuel: "It does not feel fun at all", then "Yes, build one day" to hunting EON instead of only fixing alarms. One rough day to find out **if it is fun**. It is on top of `cbb90f4` (version 10) and the normal game still runs from START. The plan and every number: `docs/HUNT_DAY.md`. **To publish as version 11**, after the Studio run below: Samuel wrote "Publish it" on Dec 23 at 9:37 PM ET, and the coordinator passes on his own message. The day scene fixes on `cloud/two-player-wip` are not inside.

**Played in Studio on Dec 23, on branch `hunt-publish`, not published yet:** it works from start to finish alone on a PC. What was fixed and what was not checked is at the end of `docs/PLAYTEST_NOTES.md`. Nobody has heard it, and the script analysis is still to do.

## Jump straight to it

1. `git fetch`, check out `cloud/hunt-day`, build `default.project.json`, open it.
2. Set `Hunt` = true on Workspace, then Play. No menu, straight into the day.
3. In a published place it is the **HUNT EON** button beside START.

Shortcuts on Workspace during play: `HuntTrace` = 4, 8 or 12 (one, two or three plugs ready now), `HuntCall` = `True` or `Fake`, `HuntBase` = 1 to 100.

## Play it in this order, phone size and touch first

1. **Start.** No red errors. The board over the table shows today's word, two names and three places, and reads from the consoles.
2. **First alarms.** One at a time, a quiet gap after each. A quick win lights two dots, a slow one one. Each alarm shows once: in the line at the top, or on its marker when you are close.
3. **A call.** `HuntCall` = `Fake`: one of its three facts does not match the board. TRUST and CUT IT are easy to hit by thumb. Then `True`.
4. **FOUND IT** at four dots. The line says where, the way there opens, the car is in the yard.
5. **The car.** One prompt for each seat, the doors move, GET OUT is always there, also while driving slowly.
6. **The strike.** Over the jump, then the guards. Their red line follows you, stops, then fires: is there time to get behind something? Is it clear that you are hurt?
7. **The plugs.** Hold to pull. After one, leave or go for the next if you waited for more.
8. **Home.** Drones on the road. The core counts in the yard. That plug is dark on the screens and that trick is gone.
9. **Again.** EON is at a new place and the board has changed.
10. **A bomber** over the yard at two notches (`HuntTrace` = 8). Shoot it down once, let one through once.
11. **The end.** Win, lose (`HuntBase` = 5, then lose an alarm) and dark. The card shows, AGAIN starts a new day.
12. **Two players** (`test.project.json`): one drives out, one stays. An alarm beaten at home takes a drone off the road, a lost one adds one. Both out: the base is left alone.
13. **START** still plays the normal game: 19 mini games, menu, duties, days.

Write what you find in `docs/PLAYTEST_NOTES.md`.

## Only a person can judge

- Is it fun, and do you want another day right after?
- Is leaving early or staying a real choice, or is one always right?
- Is the call card readable in time, or a coin flip?
- Do the guards feel fair, and does shooting them feel good?
- Is the top of a phone screen too full with an alarm, a call and news at once?
- The sound of it. Nothing new was made, only sounds that were already there.

## Known limits

- The truck can probably carry the core home too, but only the car is tested.
- Of the four things from the version 9 play test, this has the car doors (in the normal game too) and the alarms that show once (hunting day only). The pole in the car scene is untouched.
- `Sortie`, `Crisis`, `Hazards`, `Duty`, `Car`, `CrisisHud`, `PhaseHud`, `Screens` and `Menu` have small edits behind a hunting day check.

---

# Handoff: cloud/cyber-systems

Built on Dec 23, 2026 by a cloud Claude session while the Mac session was out of usage.
Branched from `origin/setup/rojo-starter` at `991eacf` ("Work in progress: new crew models and store art script").
Nothing here has been run in Roblox Studio. Everything below still needs a playtest.

Samuel asked for work the Mac was not doing, so this branch leaves the truck, the duty system, HazardHud, CrisisHud's logic, the crew faces and the round and loss flow alone.

## Start here

- **Working in parallel:** `docs/PARALLEL_PLAN.md` has who owns which files, the branches, the shared contracts and both work queues. `docs/CLAUDE_CODE_START.md` has the prompt to paste into the first Claude Code session.
- **Review board:** Samuel's private page with pictures, sounds and Keep or Swap: https://claude.ai/artifact/C8J7KwiEP5Hooi9ShkvH4B (the page itself is the source).

## Playtest this first (in this order)

Nothing here has been played or heard yet. Write one line per item in `docs/PLAYTEST_NOTES.md`: works, broken, or a number to change. Do 1 to 7 for CC1. The longer lists further down are for when something looks wrong.

1. **It starts.** Open the place, play solo. No red errors in the output. Wait a minute for the library sounds to load.
2. **One assault.** Set Workspace `SkipTo = Assault`. The music starts, a new strike gives one low brass blast, and strikes close together do not blast again. Beat one strike, let one run out.
3. **Nothing piles up.** In the same assault, is there ever a moment that is only noise? Set Workspace `Moment = LastWave`: one long air raid siren that fades out by itself while the music carries on.
4. **The takeover builds.** In Quiet, set `TakeoverStage` on `ReplicatedStorage.Round` from 1 to 6. Each step is darker. The building groans about once every one to two minutes, only in Quiet, and never over an alarm or EON.
5. **Weak systems.** Lose a system, win it back: an amber note, a faint crackle, less time there. Still weak two rounds later. Whole again in a new game.
6. **The mini games**, one minute each: `Strike` = `Radar`, `Swipe`, `Logs`, `Patch`, `Flood`, `Isolate`, `Backup`, `Manifest`. They read on a phone-sized view and the time feels fair.
7. **Doors, cars, prying, smashing.** Open a door with the card, pry one, unscrew a panel, get in and out of the car and the truck, shoot a drone (Workspace `Hazard = Bomber`), carry a crate. Each has one clear sound, from the right place, and none is annoying the tenth time.
8. **Sound mix check** (below). A quick pass now, the full pass in CC7.
9. **EON's voice**, only in a published place: deep, one line at a time, always easy to hear.
10. **The two-player games:** the 12 fixes in round 9 need a look (CC12).

### Sound mix check (must be done before release)

Set the volume so EON's voice is comfortable, then do not touch it again. Listen on headphones, then laptop speakers, then a phone. All bus numbers are in `Mix.LEVEL` in `src/client/Mix.luau`, in dB: 3 is a small step, 6 a big one.

| Play this | Listen for | If not, change |
|---|---|---|
| A quiet base for two minutes | You notice the room, not a hum. Nothing nags | `Room` down, or `BED_GAIN` in `Dread.luau` |
| EON speaks during an assault | Every word is clear. The music steps back and returns smoothly | `Mix.DUCK.Voice.Music`, then `Voice` |
| A new strike in loud music | You hear it at once and do not flinch | `Alarm`, or `Alert` volume in `SoundSwap.luau` |
| A strike lands, a system falls | The two biggest hits in the game, deep and not harsh | `Impact` |
| Tap through a mini game | Small, dry clicks well under everything | `Small` |
| Walk, drive, open doors | Close things are clear, far things are far | `World` |
| Between rounds, then an assault | A real step up in loudness and energy | `LEVEL` in `Soundtrack.luau` |
| Any two tracks in one list | The same loudness. Tracks marked "unmeasured" are guesses | that track's `loud` (higher makes it quieter) |
| **The busiest moment:** `Moment = LastWave`, two strikes running, a system falling, and EON speaking | You can still pick out EON and the newest alarm. Nothing crackles or distorts | `Mix.CAP`, `Mix.TOTAL`, then the limiter's `Threshold` |

Measured: the loudness of the older music tracks (the ones without "unmeasured" beside them). Everything else is an estimate.

## Models (Dec 23, about 8 PM ET), branch `cloud/models`: 50 models in place of blocks

Samuel: "Can you build all the blender stuff?" The branch sits on `cloud/bigger-base` (52aac89). The list, the sizes and what stays blocks on purpose are in `docs/MODELS.md`.

| Set | Models | Meshes | Triangles | Key in `roblox_ids.json` |
|---|---|---|---|---|
| `assets/basement/basement.glb` | 14 | 68 | 19,830 | RogueBasement |
| `assets/tower/tower.glb` | 20 | 90 | 27,558 | RogueTower |
| `assets/gear/gear.glb` | 16 | 66 | 16,413 | RogueGear |

- **Nothing is uploaded, and the branch is safe to merge without it.** Every place that wears a model keeps its blocks, and shows them until that model's ids are there. A model comes in whole or not at all.
- Under a model the blocks are still what you bump into. They are unseen and carry the attribute `Modelled`, which shots and the sidearm treat as a wall.
- The hands, the floor and the hotbar all show the same item models (`ItemKinds.Models`, `Props.share`).
- Two crates in the food store stood in each other. They stand side by side now, with or without models.
- **Blender:** the build scripts run on Blender 3 to 5 (`assets/compat.py`). The older props come out the same, piece for piece. `assets/car/build_car.py` still needs the old Blender.
- **Pictures without Studio:** `tools/preview/world.luau` and `tools/preview/rooms.py` draw the base with the models in it. How is at the top of each.
- **Merging on version 10:** two small clashes, both from the bigger base and not the models. `WaterRoom.luau`: `CFrame.Angles(0, 0, share * math.pi * 5) + SHIFT` (your clockwise turn, our shift). `PhaseHud.luau`: keep yours. A trial merge done that way passes all 533 tests, with and without the models.
- Checks: 533 passed, 0 failed, with and without pretend models (`ROGUE_MODELS`); both rojo builds; selene 0 errors. **Not seen in Studio.**

### Uploading them (Samuel said "Upload them", Dec 23, 9:13 PM ET)

That covers uploading these 50 to his account and checking them in Studio. It is not an OK to publish. Work on `cloud/models` itself: no merge into `setup/rojo-starter` for this, since the rest of Rogue was paused at 8:25 PM apart from the hunting day.

1. Import the three `.glb` files in Studio to his account, like `boxy2.glb`.
2. For each import, print `Name|meshId|x,y,z` for every MeshPart, and feed the lines to `python3 tools/add_ids.py RogueBasement assets/basement/parts.json` (then `RogueTower` with `assets/tower/parts.json`, `RogueGear` with `assets/gear/parts.json`). Each must say nothing is missing and no size is different.
3. `python3 tools/make_models.py`, then the tests and both builds.
4. Look, with `Config.BiggerBase = true`:
   - the search lamp tilted far down: do its sides stay clear of the pins of its mount?
   - bomber and spy at the far end of the yard: easy to tell apart?
   - the sidearm in the hand, and each item in the hand, on the floor and in the hotbar: right size, right way round?
   - the intake fan turns, the key and the breaker lever move, the lamps go out in a blackout and come back
   - the mast and the fence from the hall on a phone-sized view: does thin steel flicker?
   - the frame rate in the yard with the tower in view
5. Send Samuel pictures.

### Uploaded and seen in Studio (Dec 23, 9:45 PM ET). Not published

Account assets, all approved: RogueBasement `88199618771194`, RogueTower `128009627934491`, RogueGear `99575127696283`. All 224 mesh ids are in `assets/roblox_ids.json`: none missing, no size different, every one loads. 533 tests pass, both builds work.

Seen with `Config.BiggerBase = true` (switched on in a test copy only, it is still false here):

- 45 of the 50 stand in the world at the start. The search lamp, its mount, the power plug, the spy and the sidearm came in during play. The bomber was only seen standing still, and the extinguisher's nozzle in a line-up, not in use.
- Search lamp: clear of its mount, by eye, tilted 75 and 90 degrees down.
- Bomber and spy: clearly different outlines from 110 studs.
- Sidearm and crowbar in the hand: right size, right way round. The crowbar's hotbar picture is right. The other items were seen in a line-up only.
- The intake fan turns in a gale. **The key and the breaker lever were not seen moving.**
- **Blackout: the basement, water room and control room lamps stay lit.** `client/Lights.luau` only knows the hall's `CeilingLights`. This is the bigger base's wiring, not the models.
- Frame rate on this Mac, one player: yard with the tower 60, hall 60, cooling hall 57.
- **Not checked:** flicker of thin steel on a phone-sized view, a real phone, more than one player.
- Samuel, seeing the pictures: "The ui is way too cluttered". This branch still has the old top bar; version 10 has the short one, so keep that `PhaseHud` when merging.

Open Cloud only took the files from inside `~/projects/rogue`, not from another checkout.

An idea, not built: the pistol's slide is its own piece (`Slide`) and could kick back 0.24 studs on a shot.

## Round 12 (Dec 23, about 6:40 PM ET): the bigger base, all of it

On `cloud/bigger-base`, with your `91d0087` merged in. Samuel said "Build it" to a base on three levels, and wants the cloud to write as much as possible. **Nothing in the game changes while `Config.BiggerBase` is off.**

- The basement with two stairs and the pole, the systems and the flood down there, the control room, the comms tower, EON's live areas, arrows, new shots, and Dead air after the first win.
- Your part is **CC15** in `docs/PARALLEL_PLAN.md`: merge, walk it, fix what looks wrong, show Samuel. The traps are in `docs/BIGGER_BASE.md`.
- `cloud/drones-fires` (days, items, drones, shooting, fires) is merged in, so this is one version to walk and play. A fire starts at the thing that failed in the room it stands in, and in Dead air the bomber goes for the tower.
- 533 tests pass, with the switch off and on.
- **Not part of version 9.**
- Not an OK to publish.
## Drones, shooting and fires (Dec 23, about 6:45 PM ET), branch `cloud/drones-fires`

Samuel: drones only outside, a bomber that rams things and blows up and a spy that makes EON faster while it watches you. Shooting must feel good. A fire only starts when something failed that you can see. Your menu, crews, break and gun model are kept. No OK to publish.

**Inside this branch:** `setup/rojo-starter` at `91d0087`, `cloud/items-faces` at `972a9ec`, and `cloud/two-player-wip` at `607520b` (days joined to the break, round 12). So **merging this one brings all three**. Not inside: `cloud/bigger-base`, which clashes with this one in `Cinema`, `Duty`, two test files and the docs. That join comes later.

**Tested outside Studio only.** All 412 tests pass and both places build. Nobody has seen, heard or felt any of this.

**What is new**

- **Bomber** (`Drones.luau`, numbers in `DroneRules.luau`): comes in over the road, lines up with a red line on the transformers, the dish or the garage, then dives. 4 hits bring it down. The transformers cost 12 seconds of light and start a surge fire, the dish hides which console EON goes for next for 22 seconds, the garage leaves a fire in the doorway. Each also takes 12% of the base.
- **Spy:** hangs in front of the garage, or follows whoever is outside. While it sees somebody a sign says EON SEES YOU and the next strike comes 1.6 times as fast. Get out of its sight, or 3 hits. It leaves after 45 seconds.
- **Shooting:** 0.15 s between shots, 16 in the clip, 1.1 s to reload. Kick, spread that settles, tracers, flash, hit marks, a health bar on the target and a buzz. On a phone you can aim by dragging the thumb that is on FIRE, with a gentle pull to the target. The server checks each shot, and only walls, roofs and floors stop one.
- **The gun is in `Hands`:** firing takes it out and puts the other thing on the belt, and it goes back by itself after 5 seconds. With the extinguisher in the hand FIRE does not show: PUT AWAY first.
- **Fires** (`FireCauses.luau`): from a lost Breakers, Router, Splice, Override, Reboot, Flood, Pressure, Faces or Disarm, at that console; from surges in FIRESTORM; and from blasts. It crackles and smokes for 6 to 9 seconds first, and foam then stops it. The marker says why: FRIED SERVER, POWER SURGE, SHORT CIRCUIT, OVERHEATED. No timer starts one any more.
- **Small edits in your files:** `init.server.luau` (FIRESTORM's line, THE SWARM's hazards), `init.client.luau` (`DroneFx`), `Duty` (two jobs), `Cinema` (THE SWARM's second shot is outside), `Crisis` (one line for the spy).

**Play this in Studio**, at phone size with touch first, then mouse and pad. Set these on Workspace:

1. `Hazard = Bomber`. Can you see it, its line and its lamp from the garage door? Shoot it down, then let one through for each target. The dive should be smooth.
2. `Hazard = Spy`. Stand in the hall in line with the garage door, then step aside: the sign comes and goes. Walk round the building: it follows and never goes through a wall.
3. **The feel of shooting,** the most important one. Tap, hold, reload, drag the thumb. Too much kick, too little, too easy? `GAP`, the kick and `ASSIST` are at the top of `Gunplay.luau`.
4. **The arm:** does it point where you aim? `Moves.luau` also moves the right arm near a flame, and I could not tell which one wins.
5. Shoot from the car and the truck bed in a mission, driving and standing, and on foot over a fence and from behind a desk.
6. Lose `Strike = Override`, then `Breakers`: that console smokes, then burns, and the marker says why. Lose `Phish`: no fire.
7. `Twist = FIRESTORM`: the lights dip, then one machine goes at a time. `Twist = THE SWARM`: all of it stays outside.
8. Take the extinguisher, put out smoke before it burns, PUT AWAY, then FIRE at a drone.
9. Two players: you see the other one's gun, tracers and drones, and both can hit the same drone.
10. Listen: the bomber's blast, and that nothing is too loud. I left your drone levels, drums and EON's voice alone.
11. With the days in: can you see the drones, the red line and the tracers in daylight and at dusk as well as at night? No FIRE button and no EON SEES YOU sign during a film.

## Items, hands and faces (Dec 23, about 6:20 PM ET), branch `cloud/items-faces`

Samuel: items must be able to be equipped and put away, the extinguisher must not stay stuck in the hand, and the faces must look serious. On top of `31dd5fc`. **Tested outside Studio only** (the tests pass, both places build). Nobody has seen it in the game.

**What is new**

- `src/server/Hands.luau` is the one place that knows what a player holds. One light thing is out at a time, and a heavy load empties the hand first. Everything that is given must say how it is let go of, so nothing can get stuck.
- **Items:** Z, up on a pad, or the new PUT AWAY button puts away what is in the hand, and takes the last one out again. Tapping a slot, or its number, does the same for that slot. DROP only drops what is in the hand. Things work from the belt as before, and the crowbar and screwdriver come out by themselves for their job.
- **Extinguisher:** put away, it hangs on the back and keeps its charge. It has a fourth slot while you have it. DROP puts it back on the wall. The client never sent `PutBack`, which was the bug.
- **The same bug elsewhere:** the crate, the live cable, the fuel cell and the rocket part had no way to be put down. Now the same button says PUT DOWN. After a fuel cell the same player waits 3 seconds to take it again, or it could be juggled alone.
- **Faces:** the smile and the big eyes are drawn into the People meshes. `src/server/CrewFace.luau` leaves those out and puts a serious face on, from plain blocks, with nothing to upload. If `Models/Staff` is there, its eight people have faces of their own and `CrewFace` is not used. I took the stubble off person 1 there, because it twisted the mouth.

**For your sidearm** (`Sidearm.luau`, not on GitHub when this was written)

- Take it out with `Hands.offer(player, "Sidearm", stow)`, where `stow` takes the model off. It returns false if something else is in the hand or the player has just put their hands empty. Then PUT AWAY works for it with no more code. Use `Hands.take` where it must come out, such as when a new threat starts.
- Call `Hands.free(player, "Sidearm")` if you take it away yourself.
- Read the player attributes `InHand` and `Load` instead of guessing from `Carrying`. Entries in `Carrying` now also have `hand`, true for the one that is out, and the first entry is no longer always the one in the hand.
- `Tool` still means the extinguisher is in the hand. `Can` is its charge for as long as the player has it.

**Small edits in other files:** `Hazards` (extinguisher and fuel cell), `MoreHazards` (cable), `Errands` (crate), `Sortie` (rocket part), `Doors` (two lines), both `Moves` files, one spot in `View.THUMB`.

**Play this in Studio**, at phone size with touch, then with keys:

1. Pick up a crowbar: it is in the hand. PUT AWAY: on the belt. TAKE OUT: back. Pick up two more: they go on the belt, and nothing overlaps on the body.
2. The PUT AWAY and DROP buttons are clear of RUN, LIGHT, SPRAY and the jump button.
3. Take an extinguisher: the crowbar goes to the belt. Spray, put it away, look at it on the back, take it out: the charge is as it was. DROP: gone.
4. Pry a store with the crowbar on the belt: it comes out and goes back after.
5. Pick up the crate, a dead cable, a fuel cell and the rocket part, one at a time, and put each down half way. They land on the floor and can be picked up again. Put the rocket part down beside a trench too.
6. Get in the car with something in the hand: it goes to the belt. Die with the extinguisher out: the hand is empty after.
7. Faces: look at two or more players close up and from 20 studs, in the hall's light and in red light. They should read as stern. The lids and brows should not flicker, and nothing should float off the skin when the head turns.
8. Pad: up, down, left and right on the D-pad.

## Round 12 (Dec 23, evening ET): the day scenes are built

**The break is joined up.** `setup/rojo-starter` at `60341b9` (menu, crews, break, sidearms) is merged in here, with the night before your card and the morning after it. This branch is ready to take.

Samuel wants as much as possible done in the cloud, so CC14 was built here. On both cloud branches. **This one does change the game**: there are days, films between them, and daylight outside.

- 27 pictures, the sky through the day, the server part and the word changes. The files, the calls in `init.server.luau` and how to play one film by hand are under "The days" in `docs/CUTSCENES.md`.
- **Yours is CC14** in `docs/PARALLEL_PLAN.md`: merge it with your break, then look at five things in Studio.
- **Changed in your files:** `Break.luau` and `BreakHud.luau` say DAY where they said ROUND, and the big "ROUND 3" at the end is gone, because the morning opens with "DAY 3". `init.server.luau` has the calls. The two voice tests expect your new pitch, and a third number beside them (`takeover_sound.spec.luau`, stage 5) went from -6 to -3 for the same reason.
- `EonVoice` and `Soundtrack` are as you left them, `STING_REST` and `HIGH_GAIN` too.
- The scenes copy each player's own crew model, whichever set it is. Tried here with the eight new people from `assets/boxy2`: they stand, sit and sleep right, with their own faces. They show up once `Models/Staff` is in the place.
- Nobody has seen any of it in the game. The framing was checked with rough box drawings only. Light and color are guesses, outside daylight most of all.
- To switch parts off: `DaySky.ENABLED = false` for the sky. Without the call to `DayFilms.newGame()` there are no days and no films.
- The other cloud branches are separate and not merged here: `cloud/items-faces`, `cloud/bigger-base`, `cloud/drones-fires`. Tried with `cloud/items-faces` (972a9ec) in a copy: only this file and `tests_pure/support/roblox.luau` clash. Keep both sides of each: from this branch `SetControlPoints`, `GetControlPoints` and `Path2DControlPoint`, from the other one everything else. Then all tests pass.

## Round 11 (Dec 23, about 6 PM ET): rounds become days

Samuel said "Yes, do days". On both cloud branches, on top of `29514d7`. Only the picking, the words and the sound; round 12 built the rest.

- New: `src/shared/Days.luau` picks the night and the morning after each round, with the words. `SceneCues.PICTURES` and `SceneSounds.day` are their sound. No new recordings, so nothing more to load.
- Tested for every order of won and lost days, with the takeover slow and fast: no picture comes twice in a game, every film is 5 to 8 seconds, and the words have time to be read.
- Merging the line in SHUT DOWN: `SceneCues` finds that shot by "For the first time", so the new wording works with no other change.
- Listen for: the thump on the title. It should feel like a page turning, not like another hit on the base. If it is too much, lower its `share` in the five Dawn pictures.

## Round 10 (Dec 23, about 5:20 PM ET): a thin line from each name to its plane

Your note under CC12 said that at level 5 it is sometimes hard to see which plane a name belongs to in Ghost flights. Samuel said "Add the thin lines". On both cloud branches, on top of your `29514d7`.

- Each callsign has a thin line to its own plane, on both consoles. It turns red and fades with the name when the plane is shot down. Where it goes is `RadarTags.thread`, how it looks is in `RadarTwo.luau` (`THREAD_CLEAR`, and `Tags.THREAD` for how thick).
- Measured outside Studio at level 5: for about 3 names in 10 another plane is as close as the right one, so the lines were worth adding. No line runs through another plane in 25 games a level.
- **Recheck in Studio (CC13):** phone size at level 5, both consoles. Can you see the line at all at 0.62 size (it is 2 px at full size)? Can you tell at a glance whose name it is when two planes are close? Does it look right with the bracket on? If it is too faint, set `Tags.THREAD` to 3 before anything else.
- **The one-player radar is not changed.** Its names sit right beside their planes, so whose name it is is clearer there. But it still has the old small words in a fixed place: by the numbers, names touch in about two moments out of three at level 5, and one in seven at level 1. That is an estimate from letter widths, so look at it once in Studio (`Strike = Radar`, `StrikeLevel = 5`). It could use the same `RadarTags` if Samuel wants it.

## Round 9 (Dec 23, about 5 PM ET): the 12 two-player faults

Samuel asked for all 12 on the list in `docs/PLAYTEST_NOTES.md` ("yours (two-player games)"). Each was real when checked against `cc972fa`. They are fixed on `cloud/two-player-wip`, and `cloud/cyber-systems` is at the same commit, so **merge either one**. Version 8 does not have them: they go in the next update.

Tested outside Studio only. Nobody has looked at these screens since the change. **What to recheck is the last column** (task CC12 in the plan).

| # | Fault | What it does now | Tested here | Recheck in Studio |
|---|---|---|---|---|
| 1 | A dead player still worked a console | `isAt` in `Crisis.luau` needs a living player, so this covers every console, one or two players. A dead player is also taken off the strike's list if their own screen never said so | Yes | Die at a console in a game for two. The partner is told, and can finish |
| 2 | Override charged for every hit of a wrong key | The keypad rests for 0.8 s after a wrong key, and while they swap. The panel sends nothing then | Yes | Hammer a wrong key: one loss of 3 s. Does 0.8 s feel fair? (`OverrideDuo.REST`) |
| 3 | A signature stayed after its player left | When someone leaves, both signatures go, and a restore that was about to start stops | Yes | Sign, walk off, and look at the partner's panel |
| 4 | A callout could arrive as another word | The button sends the word, not its place. The server passes it on only if it is still in the list, and drops it if not | Yes | Code lock at level 3 or up: press a letter just as the letters change |
| 5 | Code lock charged for a press that was right when made | The letter before the change still counts for 0.45 s, and stops the wheel | Yes | Nothing special |
| 6 | Small name tags in Ghost flights | Words 18 px instead of 14, and at least 30 px to press | Size only | Phone size, both sides |
| 7 | The bracket covered the first letter | The words start outside the bracket | Yes | Lock one on each side of the scope |
| 8 | A spotter alone was told to talk to a gunner | Says that the launcher fires by itself | Yes | One player, AVIATION, first console |
| 9 | TOP HALF showed through the button on it | The name is hidden while the button is there. The button's words are shorter ("TOP HALF: TURN OVER") | Yes | One player in Worm, both halves |
| 10 | A line wrapped in Pressure | "SAY:" and "LET GO!" are two lines on purpose. The title and the bottom line shrink rather than wrap | No | Phone size, with the partner's gauge in amber |
| 11 | The second console asked for a partner when alone | With one player alive, both consoles of these six games have the same prompt. It changes back when a second one is up again | Yes | One player: read both prompts |
| 12 | Tags of two close planes on top of each other | Each callsign picks a free side of its plane (`src/shared/Cyber/RadarTags.luau`) and stays there until something is in its way | Yes, 25 games a level | Levels 4 and 5, both sides. A callsign should not jump about |

- **12 is not perfect at levels 4 and 5.** With seven or eight planes there is not always room: in about 1 moment in 25 at level 5 two names still touch (it was 3 in 4). If that bothers anyone, use fewer planes for two players rather than smaller words.
- The older one-player radar (`MiniGames/Radar.luau`) still has the small tags. Not changed, because nobody asked.
- **Your two empty lines in `Story.luau`:** the cues land. SHUT DOWN plays shots 1 to 6 and OVERRUN 1 to 6, with yours as shot 2 and shot 5.
- **The asset that does not load** (`73065524581423`) is not in our source, so none of these files asks for it by number. The output line in Studio says which script or object does.
- Tests: `duos`, `duo_panels`, `crisis` and `radarduo` have new ones for the list. They fail on the old code.
- selene shows 4 errors in `Cinema.luau` and `Moves.luau` ("same block as a previous if"). They were there before this round and are only about style.

## Round 8 (Dec 23, about 2 PM ET): sound for the cutscenes, a real truck, a new car

Samuel kept all eight cutscenes. The pictures are tasks CC3 and CC9 to CC11 in the plan.

- **New `src/shared/SceneCues.luau`:** every shot of every scene, with its seconds, the story line it goes with, and its sounds. The camera should read it too.
- **New `src/client/SceneSounds.luau`:** plays it. The opening, five of the six endings, the first fall of each system and takeover stages 3 to 5 have sound now, before any picture. The rocket's film waits for the camera to start it.
- **`Mix`, `Soundtrack`, `EonVoice`:** a film quiets the room and the game's music and gives both back. EON can talk out of the drive (small and thin), and is friendly again in It let you win.
- **`WorldSounds`:** the thruster car has a library sound now (Pod Cruising Constant Whine 1). It is a sound designer's hovering craft, not a real car: the library has no electric car. Our own is still the fallback.
- **The truck** has a real Peterbilt engine and air brake waiting in CC8, because `TruckControls` is Claude Code's.
- **Not found, after a second search:** a person's steps on concrete (only robots, and uploads copied from other games, which we must not use) and a real drone. The nearest to a drone is an electric shaver (9114255768), left out for now. If nothing better turns up and Samuel wants it, add `CarWhine = { id = 9114255768, gain = 0.8 }` to `LOOPS` in `SoundSwap.luau`: only the drones use that name.
- Samuel approved all the newest sounds except the shaver for now (1:53 PM ET). He can still swap any once he hears them: that is in CC7.
- Checks: lune 153 passed, 0 failed; both rojo builds; selene 0 errors. Nothing has been heard.

Listen for, in this order: the opening from the start (does the room really go quiet, is each power-down further away), a system falling for the first time in a loud assault (is it one sound too many), stage 3 in Quiet (four bolts coming closer), then the car at rest and at full speed.

## Round 7 (Dec 23, about 1:15 PM ET): a sound for everything you touch

Samuel asked for sound effects on everything (doors, car doors, system doors, prying, smashing) without it getting cluttered.

- **New `src/client/Foley.luau`:** 28 sounds for things being handled, all recordings from Pro Sound Effects, played from where the thing is. It works out what happened from what the client already sees, so no server or HUD file changed. Small things get short sounds, and anything too far away is left out.
- **`WorldSounds.luau`:** wind, thrusters, the rocket, and steps on metal and dirt are recordings now, with our own sounds as the fallback.
- **`SoundSwap.luau`:** recordings for the names the HUD files already call (`Thunk`, `Valve`, `Hiss`, `Buzz`, `Bolt`, `Breaker`, `Unplug`, `Open`, `Torch`, `PickUp`, `Drop`).
- `Foley.ENABLED = false` turns the new ones off. Checks: lune 142 passed, 0 failed; both rojo builds; selene 0 errors. Nothing has been heard yet.

### What has a sound now

| Thing | Sound | State |
|---|---|---|
| Storage, comms and guard hut doors | open, shut, card refused | new recording |
| Wall locker | drawer opens | new recording |
| Prying a door | creak on each heave, a break and the tool dropping when it gives | new recording |
| Unscrewing a panel | ratchet, then the plate hits the floor | new recording |
| Fuse pulled, breaker lever | metal switch | new recording |
| Valve wheels, gate winch, dish brake | old hinge squeak while it turns | new recording |
| Server room door, roof dish, gate | motor, and a slam for the big door | new recording |
| Thruster car | doors, hard landing, thrusters | new recording. Its electric whine is still our own sound |
| Truck | cab doors, tailgate | new recording. Its engine is still our own sound, see CC8 |
| Drones | hit, smashed | new recording. Its buzz is still our own sound |
| Garage siege | shutter drops, hits, tears out | hits were recordings already, the rest is new |
| Fuel cell | explosion, picking it up and setting it down | new recording |
| Live cable, shocks, burns | electric arc, steam | new recording |
| Flood | the pipe bursts | new recording |
| Carrying crates, tools and items | lift, set down, tool drop | new recording |
| Rocket | engines outside and inside, catch arms | new recording |
| Steps | metal and dirt | new recording. Concrete is still our own: no good human step was found |
| Fire, consoles, mini games, strikes, systems, phases | as before | recordings already |
| Rocket hatch, seats, EON's searchlight | none, or our own scan sound | quiet on purpose for now, tell us if one is missed |

## Round 6 (Dec 23, about 1 PM ET): one master mix, and Samuel's swaps

- **Samuel's picks:** he kept everything on the board except Grand Overture, both submarine klaxons, five spare tracks, a hired voice actor and text only.
- **Swapped in:** Salvation Is In the Fight (B) for Grand Overture. A low brass blast for a new strike. An old hand-cranked siren for a hazard. The Air Raid Siren he kept plays once, on the last wave. The countdown keeps the thump, and relay clicks are only small taps inside mini games.
- **New `src/client/Mix.luau`:** every sound now goes through one of eight buses into one master with a limiter. All levels are in one table. EON is on top, then alarms and big hits, then effects and the world, then music, then taps and room sounds.
- **Less noise, by rule:** when EON talks or an alarm sounds, the rest drops and comes back slowly. At most 8 sounds at once, with a limit per bus, and the same sound never stacks on itself. Small sounds are left out before big ones.
- **Background turned down:** groans are rare (70 to 130 s apart), only in Quiet and Order, and fade out if EON or an alarm starts. The drone halves in a fight. The wall alarm sounds for 5 s when things get worse, not through the whole assault.
- **Alarm or hit, not both:** a new strike gets the brass blast, or the short music hit when the last blast was under 7 s ago.
- **A breath after each round:** 9 seconds with no music when Quiet starts, so the next build has something to grow from.
- Practices we follow, so please keep to them: music follows the action and rests between rounds; one clear thing on top at a time; several takes and small pitch changes so nothing repeats exactly; cross-fades, never cuts, except where the silence is the point; background sounds never compete with speech or alarms.
- One assumption to check: the camera's `AudioListener`s are wired into `AudioFader`s. If world sounds are silent in Studio, look at `Mix.listen`.
- Checks: lune 135 passed, 0 failed; both rojo builds; selene 0 errors.

## Round 5 (Dec 23, afternoon ET): the takeover you can hear

Samuel said the game flips from clear to red and back to clear, when he wants a takeover that builds. This is the sound half of that. The lights and the healing are CC4 in the plan.

- **One number:** `src/shared/Mood.luau` turns `Mood` (or `TakeoverStage / 6` until CC4 sets it) into everything below. It has three tiers (0, 0.3, 0.6) and some slack, so a small win never drops it back a tier. Only a new game clears it.
- **Quiet between rounds:** the music goes Calm, then `Uneasy`, then `Dread` (new lists in `Soundtrack.luau`). With no `Mood` set that is stages 0 to 1, 2 to 3 and 4 to 6. Case music turns to Dread in the last tier too.
- **Under everything:** new `src/client/Dread.luau`. A low machine drone rises from nothing and stays through assaults and wins, and the building groans now and then (rarer since round 6). It is silent in `Silence` and after a loss. `Dread.ENABLED = false` turns it off.
- **Each new stage:** the music drops out for a second, a string sting hits, and EON says the stage line that is on the screen.
- **Assaults:** late in the takeover Doom comes in with 1 system lost instead of 2, and below up to 60% base instead of 40%. Hero after a comeback gets shorter, 35 s down to 20 s. A win still gets Hero.
- **EON's voice:** gets lower (4 to 6 semitones down), slower, rougher, drier and louder over the suit radio. Numbers are in `Mood.voice`; `PITCH_BY_EAR` and `SPEED_BY_EAR` in `EonVoice.luau` shift the whole range.
- **EON's lines:** `src/shared/EonLines.luau`. New lines for each system taken, a system won back, an assault starting and the quiet between rounds, in three tiers from polite to openly cruel.
- **Weak systems (a rule change):** a system won back, or still held when a round ends, stays weak for the rest of the game. Its strikes have 85% of the usual time. It never heals and never gets worse; only a new game (`Wins` and `Losses` both back to 0) resets it. `Crisis.luau` sets `Scarred`, a JSON list of names. The console keeps a faint crackle, a short electrical flicker plays when it comes back, and an amber note says WEAKENED, LESS TIME THERE. Samuel chose both the lost time and no healing (Dec 23), so tune `SCAR_CLOCK` in the playtest but do not remove either.
- **Tests:** `tests_pure/support/roblox.luau` is a small pretend Roblox, so the real sound modules and the real `Crisis.luau` can run under Lune. `takeover_sound.spec.luau` plays six rounds through them.
- Checks: lune 127 passed, 0 failed; both rojo builds; selene 0 errors. **Nothing has been heard.** The new tracks' `loud` values and all new volumes are guesses.

Playtest these (Studio, then a published place for the voice):
1. Set `TakeoverStage` on `ReplicatedStorage.Round` to 1, 2, 3, 4, 5, 6 in turn, during Quiet. Each step: a second of silence, the sting, then darker. Uneasy starts at 2 and Dread at 4. A track change should cross-fade and never cut.
2. At stage 6, is the drone felt and not annoying after five minutes? Tune `BED_GAIN` and `GROAN_VOLUME` in `Dread.luau`.
3. At stage 5, win a round: Hero should still feel like relief over the drone. Then lose one: total silence at the black screen.
4. In a published place, hear EON at stage 1 and stage 6 back to back. If 6 sounds like a cartoon, raise `PITCH_BY_EAR` to 1.
5. Lose a system, win it back: power-up, flicker, faint crackle, the amber note, and less time on the next strike there. It is still weak two rounds later, and whole again in a new game.

## On this branch only (`cloud/two-player-wip`): six two-player games and callout buttons

Do not merge this into `setup/rojo-starter` until CC5 is done. **None of the six screens, nor the callout buttons, has been looked at.** The rules, the server side, the one-player fallbacks and what each press asks for are tested outside Studio. How they are laid out is not.

| Game | Kind | Who does what | With one player |
|---|---|---|---|
| Ghost flights | `RadarTwo`, at AVIATION | The spotter sees the ghosts and holds a lock. The gunner fires. A missile only hits what is still locked when it arrives | A lone spotter's launcher fires by itself. A lone gunner is shown the ghosts now and then |
| Worm | `IsolateTwo` | Half the network each. Both cuts have to be in the same numbered gap | Both halves, and the worm at half speed |
| Override | `OverrideTwo` | One sees nine keys flash and calls them. The other presses. They swap each round. From level 3 one red key is EON's and has to be left out | Watch, then press from memory |
| Code lock | `DecryptTwo` | Two letter wheels each, and the letters they stop on are on the partner's screen. From level 3 the letters change every 12 to 16 s | All four wheels, with their letters |
| Ransomware | `BackupTwo` | One scanner (which are scrambled), one vault (which are damaged). Both sign the newest good one. Two servers, and they swap | Sees both, signs for both |
| Pressure | `ValvesTwo`, at WATER | A wheel each, and the gauge that shows a surge coming is on the partner's screen: "let go!" | Sees the gauge of the wheel in hand and can switch wheels |

- **Callout buttons** for players without a voice: up to ten short words beside the panel of any game for two (also Keys, the device, the bomb, the pump and the rod). A press shows the word big at the top of the partner's panel with a sound. Only words from `src/shared/Callouts.luau` can be sent, so there is nothing to filter. Gamepad: bumpers pick, right trigger sends.
- Files: rules in `src/shared/Cyber/*Duo.luau`, screens in `src/client/MiniGames/*Two.luau`, buttons in `src/client/Callouts.luau`, server in `Crisis.luau`. Shared edits in `CrisisHud.luau`: names in DUOS, two DUMPS lines, and one block that starts the callouts.
- The rules modules load a neighbour with `require("./Name")`, and `Callouts` uses `require("./Cyber/Name")`. Check that this works in your Studio version.
- The clock for each is a guess: 50 to 54 s (`KINDS` in `Crisis.luau`). In the tests a careful pair beats every level in time.

Check in Studio, with two players in `test.project.json` and then with one:
1. Workspace `Strike` = each kind in the table. Look at both sides at phone size (the game area is 520 x 270) before anything else: is anything cut off, overlapping or too small to tap?
2. The callout buttons on a phone and on a wide screen: do they sit clear of the panel, the jump button and the leave button? On a tall screen they go under the panel.
3. Can two people who have never seen it work out who does what from the words on the panel?
4. Play one game with nobody talking, using only the callouts. Is it possible, and is it fun?
5. One player leaves half way: the game carries on for the other.
6. Mouse, touch and gamepad on both sides. In Code lock, does a stop feel fair with a slow connection (`LATE` in `DecryptDuo.luau`)?

## Round 4 (Dec 23, about 11 AM ET)

- **Ghost flights:** picking a tag fires an interceptor from the middle of the scope. A ghost goes up in a burst; a real plane gets ABORT: CIVILIAN halfway and costs time. New library sounds: Launch and Splash (`SoundSwap.luau`), with the pack's Hiss and Bolt standing in until they load.
- **SPOOFED (new, kind `Swipe`):** one card at a time, an email or a connection with 2 or 3 big facts. Swipe left to block, right to trust, or tap BLOCK / TRUST, or LB / RB on a gamepad. It replaces Phishing and Fake certificate in `SOLO` (their files stay, unused). Registered in `Crisis.luau` KINDS and SOLO and in CrisisHud's GAMES list (one more name).
- **Stolen login, simpler:** 3 to 5 accounts, each a row of big icons on a day clock. Tap the account and LOCK. Tips at levels 1 and 2.
- **Zero day, simpler:** 1 or 2 warning cards and 3 to 6 big tiles. Tap every tile a card hits. From level 3, outside tiles under attack go first, and one look-alike tile is safe. Goal line: "Patch every tile the cards warn about".
- **Countdown:** the last 5 seconds play a deep thump each second, not a click (`Soundtrack.COUNTDOWN`).
- Checks: lune 108 passed, 0 failed; both rojo builds; selene 0 errors on changed files.

Playtest these:
1. `Strike = Radar` at AVIATION: tap a ghost, see the missile fly and the burst; tap a real plane, see ABORT and lose time. Several missiles can be in the air at once.
2. `Strike = Swipe`: drag cards both ways on touch, use the buttons, and LB / RB on a gamepad. Check that a rotated card clips at the panel's edge.
3. `Strike = Logs` and `Strike = Patch` at levels 1, 3 and 5: the icons read on a phone, and the time feels fair.
4. `tests/cyber_check.luau` still covers Phish and Certs; add Swipe when convenient.

## What changed

### 1. Nine new cyber defense mini games

Each is a client panel in `src/client/MiniGames/` plus a pure puzzle module in `src/shared/Cyber/` (no `game` in it, so it can be tested outside Studio).

| Kind | Title | Real technique | Where |
|---|---|---|---|
| Manifest | TAMPERED FOOD | Supply chain integrity: check shipment fingerprints against the signed depot ledger, quarantine the ones that do not match | FOOD system game |
| Radar | GHOST FLIGHTS | ADS-B spoofing: drop the flights that primary radar cannot see, or that jump impossibly | AVIATION system game |
| Phish | PHISHING | Email header checks: look-alike domains, SPF/DKIM fail, hidden link, odd reply-to | solo strike |
| Logs | STOLEN LOGIN | Sign-in log hunt: impossible travel, failed burst then success, new device at night then admin | solo strike |
| Isolate | WORM | Network segmentation: cut links so the worm cannot reach the critical node, within the min-cut budget | solo strike |
| Patch | ZERO DAY | Vulnerability management: patch only what the advisories hit, exposed and exploited first, real version compare | solo strike |
| Certs | FAKE CERTIFICATE | TLS certificate checks: wrong host, bad dates, untrusted issuer, pinned fingerprint | solo strike, drones |
| Backup | RANSOMWARE | Backup recovery: high entropy marks encrypted snapshots; restore the newest clean one that passes its checksum | solo strike, blackout |
| Flood | DDOS | Traffic filtering: block in-step bot bursts, keep ragged real users, hold the load under the line | solo strike, shock |

All support mouse, touch and gamepad, and scale over levels 1 to 5. From level 3, Certs, Backup and Flood each have an EON trick (a fake certificate where only the pinned fingerprint is wrong, a VERIFIED CLEAN stamp on the first infected backup, and a flood that moves to new address blocks once cut while one real source is as loud as a bot). Names, domains and advisories are made up.

### 2. FOOD and AVIATION are systems now

Behind `Config.FiveSystems = true` (set it to false for exactly the old three-system game).

- **FOOD:** give it up with SHORT RATIONS (for 20 s every mini game mistake costs 3x time). While EON holds it, each lost strike takes 8 more off the base.
- **AVIATION:** give it up with GROUND ALL FLIGHTS (for 20 s the next target is hidden: no amber glow, NEXT ???, no duty call-outs). While EON holds it, drones come every 24 s.
- **Loss rule:** `Config.SystemsToLose = 3`. The assault is lost when EON holds any three systems, the same count as before.
- New client module `src/client/SystemEffects.luau` shows the short notes for these at the bottom of the screen.
- PhaseHud shows five system icons when the switch is on.

### 3. Sound and music

Samuel said there is no real background soundtrack and the alerts sound like a fast-food ordering system. The cause was found and fixed in code:

- The own synth UI sounds were bright tuned beeps (Good was a two-note "order ready" ding, Clear a C-major jingle, Alert a pager beep, Strike a cutlery crash). They are now swapped for Roblox library sounds (switches, relays, klaxons, deep booms, power-downs). All of it is in `src/client/SoundSwap.luau`, with `SoundSwap.ENABLED` to turn it off. If a library sound has not loaded yet, the old pack sound plays, so nothing goes silent.
- Music was very quiet (about -25 to -18 dBFS). The levels are now 1.6x louder.
- Assault phase 1 used the same tracks as the calm case music. It now has its own tense tracks.
- Tracks now loop and cross-fade about 12 s before they end, so there is no silence between tracks.
- The music was hushed before every strike. It is now hushed at most once every 12 s.
- In a case's last minute the music was ducked to 0. It now ducks to 0.35 under the Score.

### 4. Music that follows the fight, and EON's deep voice

Samuel asked for a "saving the world" or "the world is ending" soundtrack with no ticking clock, and a deep male voice for EON.

- The three clock tracks are gone from Rise1. It now has three trailer tracks (Attack Formation END, Ultimate Travesty, Blindsided).
- Two new lists in `Soundtrack.luau`: **Hero** (the team winning) and **Doom** (EON winning). During an assault `mood()` picks them: Doom when EON holds 2 or more systems or the base is under 40% (it lifts at 45%); Hero for 35 s after a system is won back while EON holds at most one, and in the closing stretch (40 s left or the last wave) when EON holds none and the base is at 60% or more. Otherwise the phase lists play as before. A mood list stays at least 25 s. After any win, Hero comes in 6 s later instead of Calm. `Soundtrack.MOOD_MUSIC = false` turns all of this off.
- New `src/client/EonVoice.luau` speaks every EON line through Roblox's AudioTextToSpeech: the round's EonLine when a case's hunt starts, the short lines in `Sounds.luau`, the satellite taunt, and EON's lines in the story scenes. Voice "1" (British male), 4 semitones down, speed 0.88, with a low double, an EQ, a little distortion and chorus, and a concrete room reverb. It comes out of the ceiling speaker and faintly over the suit radio, one line at a time, and dips the music while it speaks. `EonVoice.ENABLED = false` turns the voice off. Before this, `Sounds.luau` spoke with voice "2", a British female voice, which is why it did not sound deep.
- `init.client.luau` has one more line at the end: `require(script.EonVoice).start(room, round)`.

## Files

New:
- `src/client/MiniGames/Manifest.luau`, `Radar.luau`, `Phish.luau`, `Logs.luau`, `Isolate.luau`, `Patch.luau`
- `src/shared/Cyber/ManifestPuzzle.luau`, `RadarPuzzle.luau`, `PhishPuzzle.luau`, `LogsPuzzle.luau`, `IsolatePuzzle.luau`, `PatchPuzzle.luau`
- `src/client/SystemEffects.luau`, `src/client/SoundSwap.luau`, `src/client/EonVoice.luau`
- `tests/cyber_check.luau` (Studio check), `tests_pure/` (Lune tests and runner)
- `HANDOFF.md`

Changed:
- `src/server/Crisis.luau`: new KINDS, SOLO, FOOD and AVIATION systems, Ration and Grounded, `showTarget()`, loss at `LOSE_AT`
- `src/shared/Config.luau`: `FiveSystems`, `SystemsToLose`
- `src/client/CrisisHud.luau`: **3 lines only** (see below)
- `src/client/init.client.luau`: one line at the end, `require(script.SystemEffects).start(round)`
- `src/client/PhaseHud.luau`, `src/client/Compromise.luau`: five system icons and screens
- `src/client/Pack.luau`, `Sounds.luau`, `Soundtrack.luau`, `WorldSounds.luau`: sound swap hooks and music fixes
- `tests_play/TwoPlayerServer.server.luau`: the giving-up check covers Manifest and Radar, plus "grounded hides the next target"

## Merging with the Mac's work

The Mac was mid-merge of the truck and duty branches, touching `init.server.luau`, `HazardHud.luau`, `CrisisHud.luau`, `Duty.luau`, `DutyHud.luau` and `README.md`. This branch does not touch any of them except `CrisisHud.luau`, where only these lines changed:

1. Line 22, the GAMES list now ends with `"Manifest", "Radar", "Phish", "Logs", "Isolate", "Patch"`.
2. Two lines added to DUMPS after the Lockout line:
   - `Manifest = { text = "SHORT RATIONS", price = "mistakes cost triple", color = Color3.fromRGB(110, 235, 150) },`
   - `Radar = { text = "GROUND ALL FLIGHTS", price = "no next target", color = Color3.fromRGB(190, 150, 255) },`

Suggested order:
1. Finish the truck and duty merge on the Mac and commit it.
2. `git fetch origin && git merge origin/cloud/cyber-systems`.
3. If CrisisHud conflicts, keep the Mac's version and re-add the three lines above.
4. Run the checks and the playtest below.

README was left alone because of the merge. After merging, add FOOD and AVIATION to its systems table, add the six new kinds to the `Strike` list, and add `SoundSwap.ENABLED` / `Config.FiveSystems` to the testing shortcuts.

## Checks that were run here

- `rojo build default.project.json` and `rojo build test.project.json`: both build.
- `lune run tests_pure/run`: 95 passed, 0 failed. These check that each puzzle is the same for the same seed, solvable and fair at every level over hundreds of seeds, plus the min-cut maths against brute force and version compare edge cases. To run them: `cargo install lune --locked` (or `rokit add lune`), then `lune run tests_pure/run` from the repo folder.
- selene (plain Luau rules, config kept outside the repo): 0 errors on every new or changed file.
- **Not run:** luau-analyze strict type checking, anything in Studio.

## Playtest list

### Mini games
For each of `Phish`, `Logs`, `Isolate`, `Patch`, `Manifest`, `Radar`, `Certs`, `Backup`, `Flood`, set Workspace `Strike` to the name and check:
1. The panel opens with its game and goal line.
2. It reads on a phone layout (520 x 270 area) and with a gamepad.
3. Winning gives STOPPED. A wrong move slips and costs time. Letting it run out does its hit: Phish, Isolate, Radar and Certs bring drones, Logs and Backup a blackout, Patch, Manifest and Flood a shock.
4. Try `StrikeLevel` 1 and 5 and judge the time: a calm player should take about 15 to 25 s at level 3. Radar may be on the quick side.

### FOOD and AVIATION
1. `Strike = Manifest` at FOOD: hold SHORT RATIONS. A 20 s countdown note shows, and mistakes in other games cost 6 s instead of 2.
2. `Strike = Radar` at AVIATION: dump it. You should see NEXT ???, no amber console, no duty call-outs, and a "FLIGHTS GROUNDED" countdown. The target returns after 20 s.
3. Let Manifest run out: the F icon gets a red cross, the FOOD screens show static, and each later lost strike costs about 8 more.
4. Let Radar run out: drones come about every 24 s while EON holds AVIATION.
5. Lose any 3 of 5 systems in one assault: the round is lost. With 2 it carries on.
6. Set `Config.FiveSystems = false`: three icons, no dump at FOOD or AVIATION, the old game.
7. Two-player test (test.project.json): "giving up" passes for all five, plus "grounded hides the next target".
8. In Studio: `require(game.ServerScriptService.Tests.cyber_check)()` returns 9 lines with no errors.

### Sound (listen with phone-sized speakers too)
1. Wait about 30 s after start for the library sounds to load (players named `Swap<id>` under SoundService.RoguePack).
2. Screen buttons: a soft metal toggle, never a beep.
3. `SkipTo = Assault`: tense music from the start, clearly louder than before, and it never goes silent between tracks.
4. `Strike = Breakers`:
   - Opening: a low brass blast.
   - Taps: metal toggles.
   - A wrong move: a siren blat or buzzer.
   - Winning: a big metal switch, then a power-up sweetener.
5. Let a strike run out: a deep reverberant boom with a quiet metal crash. This is the health hit Samuel disliked.
6. A system taken: a power-down with a sub boom, then the owned console crackles. Won back: a servo powering up.
7. Phases 3 and 4: eerie low drones instead of shrill whines.
8. Case last minute: the music stays audible under the Score.
9. Set `SoundSwap.ENABLED = false`: the old sounds come back. The music changes stay.
10. Swap any sound that misses: every id and its volume is in `SoundSwap.luau` and `Soundtrack.luau`, with the store name beside it.

### Mood music and EON's voice (needs a published place for the voice)
1. `SkipTo = Assault`. Win a system back (let one fall, then beat it at its console): Hero should cross-fade in within about a second, and stay at least 25 s.
2. Let two systems fall, or the base drop under 40%: Doom comes in (after any Hero has had its 25 s). It should not flip back and forth.
3. Win an assault: 6 s after the win sound, Hero plays. Set `Soundtrack.MOOD_MUSIC = false`: Calm again, and only the phase lists in an assault.
4. Listen to the three new Rise1 tracks in phase 1. Their `loud` is a guess: if they jump out, raise `loud` toward 0.17.
5. In a published test server: EON's lines are spoken in a deep male voice, never two at once, with the music dipping a little. Try `VOICE_ID` "3" and "5", and `PITCH_BY_EAR` and `SPEED_BY_EAR` a step either way. If it sounds too buzzy, lower `edge` in `Mood.voice`; too muddy, lower `SUB_LEVEL` or `LOW_GAIN`.
6. In an unpublished Studio place the voice fails quietly and the lines stay text only. The output should show no errors from EonVoice.

## Audio assets used

All of these were looked up on the Roblox Creator Store (create.roblox.com/store/audio) on Dec 23, 2026. The sound effects are uploaded by @ProSoundEffects ("Courtesy of Pro Sound Effects"), one of Roblox's licensed audio partners, free to use in any experience. The music sits in the same Roblox library id range as the APM tracks the game already plays, listed under library labels. I did not open every music page to confirm the uploader, so check the creator line in Studio's Toolbox before publishing.

| Slot | Id | Store name | Plays |
|---|---|---|---|
| Tap | 9120094547, 9120093264, 9120102194 | Toggle Switch Metal Industrial Equipment 14, 12, 10 | console and mini game taps, screen buttons |
| Tick | 9118138693, 9118138684 | Relay Clicks 15, 14 | mini games (and the countdown if COUNTDOWN = "Tick") |
| Good | 9119727134 | Switch Impact On Flip Up Large Metal 2 | right move, game won |
| Bad | 9119159511, 9113085665 | Siren Blat 2, Alarm Buzzer 3 | wrong move |
| Alert | 1837831782 | BRAAAMS-Resonant Boom (Aaron Frensley, Film Score), first 2.2 s | new strike |
| Klaxon | 9113073742 | Air Raid Siren Old Fashioned 1, first 4 s | new hazard, Lockout |
| Siren | 9113073796 | Air Raid Siren Old Fashioned 2, 14 s | the last wave |
| Strike | 9125484526, 9125484367, 9125404340 | Deep Hits Big Reverberant Booms Rumbling Tail 1 and 2, Boom Impact Deep Distant Thumping Hits | strike lands, hazard announce |
| Count | 9125404340 | Boom Impact Deep Distant Thumping Hits (same file) | each of the last 5 seconds of a timed phase |
| Strike layer | 9116546593, 9116546326, 9116547037 | Metal Crash 4, 2, 7 | under the boom |
| Phase | 9125484743, 9125484709 | Deep Hits Big Reverberant Booms (other takes) | phase cards, defeat |
| Taken | 9117873165 + 9119661511 | Power Down 6 + Sub Boom Slapback Element 1 | a system falls |
| Freed | 9114583503, 9117882503 | Giant Servo Motor Powering Up 2, Power Up Accelerating Motors 1 | a system won back |
| Clear | 9117888197 | Power Up Sweeteners 12 | alarm or hazard cleared |
| Stall | 9113432516 | Bicycle Tire Impact Metal Dumpster 13 | an address blocked at the table |
| Static loop | 9117070077 | Neon Zaps Broken Intermittent Lights 2 | owned console, live cable |
| Hum3 loop | 9114353539 | Evil Drone Eerie 2 | assault phase 3 |
| Hum4 loop | 9114353374 | Evil Drone Deep Unsettling Rumbly Keening 3 | assault phase 4 |
| FOOD bed | 9114036693 | Deep Synthetic Drone 3 | FOOD console |
| AVIATION bed | 9114036717 | Deep Synthetic Drone 2 | AVIATION console |
| WrongBlock | 9113086633 | Alarm Buzzer 4 | wrong block in a case |
| LightsOut, Low sting | 9117872810 | Power Down 2 | case alert, integrity under 25% |
| Music Rise1 | 9044580204, 1837824826, 9042039434 | Attack Formation (END) (Epic Score), Ultimate Travesty (A) (Epic Score), Blindsided (Kosinus) | assault phase 1 |
| Music Hero | 1837823897, 9044581775, 9042040174, 9044582534 | You Were Born for This (A) (Aaron Sapp), Attack Formation (A) (Epic Score), Gates Of Freedom (Kosinus), Salvation Is In the Fight (B) (Epic Score) | the team winning, after a win |
| Music Doom | 9044584201, 9044714920, 1841554557, 9042040296 | Evil Overlord (A) (Epic Score), Massive Destruction (Kosinus), Dark Empire (KPM Main), Largely Outnumbered (Kosinus) | EON winning |
| Music Rise3 | 9044846256 | Escape Recursion (a edit 1) (KPM Trailers) | assault phase 3 |
| Sting Fear | 1835330595 | Bad Puncture Building Stabs (Aardvark), first 5 s | strike landed, defeat |
| Sting Big | 1839571500 | Sudden Impact (Kosinus), first 4 s | assault start, phases |
| Sting Hazard | 9039981895 | Hellish (Bruton TV Series) | new hazard |
| Music Uneasy | 9043585893, 9043586295 | Night Search (b), The Missing (c) (KPM Main Series, Laura Rossi Dark Drama) | quiet between rounds, middle of the takeover |
| Music Dread | 9043585865, 9043585698 | The Monster in You (b), Guilty (b) (same album) | quiet between rounds and cases, late in the takeover |
| Sting Stage | 9043590051 | The Monster in You (sting) (same album) | a new takeover stage |
| Takeover drone | 9118069484 | Reactor Start Low Pitch Throbbing Drone 4 | under everything, louder each stage |
| Building groans | 9116553418 | Metal Creaks Interior Warehouse 1 | rarely, only when it is calm |
| Scar | 9117070077 | Neon Zaps Broken Intermittent Lights 2 (first 2.2 s) | a system comes back weak |

The Laura Rossi album was opened page by page on Dec 23: uploaded by @APMOfficial, and its page says it was recorded at Abbey Road Studios.

Other verified ids that are not used yet but may be handy: 9113073796 and 9113073742 (Air Raid Siren Old Fashioned 2 and 1, 30 s), 9125709757 (Neutral Zone Alarm High Low Choral Tones, 14 s), 9120985853 (Zaps Sharp Attack 1), 9125446911 (Computer Room Power Up And Down Whirring Buzz, 19 s), 1835354876 (Time To Die Clock, Aardvark), 1837115697 (Brooding Sky, Bibliotheque).

## Review board

Samuel has a private review page with pictures of each new mini game, every music and sound pick with a "Listen on Roblox" link, and Keep or Swap beside each: https://claude.ai/artifact/C8J7KwiEP5Hooi9ShkvH4B
The pictures were drawn by running the real panel code in a stand-in Roblox under Lune, so fonts and spacing are close but not exact. Check his picks there before tuning sounds.

## Not verified

- Nothing has been heard. Every volume and every `loud` value for the new tracks is a first guess, marked "tune by ear" or "unmeasured" in the code.
- The Klaxon 3 cut at 2.6 s and the sting parts were placed blind, so a sting may click at its end.
- About 37 extra audio loads finish around 30 s after start. Roblox may throttle some. The old sounds play until they are ready.
- Mini game layout, fonts (Radar and Manifest use RobotoMono), RichText strike-through in Patch, the radar sweep rotation, and gamepad selection order.
- Strict types: the code was read for strict-mode errors but luau-analyze was not available.
- Balance: half of the 10 consoles are now systems and EON prefers systems 55% of the time, so expect more Manifest and Radar strikes and systems lost more often. Tune in `Crisis.luau` (`aim`) if it feels too hard.
- `init.server.luau`'s onFail has its own list of shock kinds, so Manifest and Patch do normal strike damage. Change that there after the Mac merge if they should hit harder.
- The last 5 seconds of a timed phase now play a deep distant thump each second (`Soundtrack.COUNTDOWN = "Thump"`), not the relay click, since Samuel does not want a ticking clock. "Tick" brings the click back, "Off" leaves those seconds to the music. Still check by ear whether the Pulse heartbeat or the case Score read as a clock.
- The FrontDoor EON recording may not match the new deep TTS voice.
- Flood's MAX label now sits above its line, and Backup's restore button says RESTORE NOW for the newest snapshot, like its column. Both checked only in the preview pictures.
- Music: recorded library tracks only (APM and Pro Sound Effects on the Creator Store). None of it was written for this game, so the Mission Impossible style theme Samuel wants would need a composer. A voice actor would be the movie-quality answer for EON.
