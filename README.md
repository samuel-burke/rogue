# Rogue

A co-op Roblox game for 2 to 8 players. Run a command base and stop a rogue AI.

## Folders

- `src/server`: runs on the server. Decides the attack, timer and result.
- `src/client`: runs on each player's device. Shows the game.
- `src/shared`: used by both.
- `audio`: Rogue's own sounds, made by `tools/render_audio.py` and `tools/render_effects.py`.
- `default.project.json`: tells Rojo where each folder goes in Roblox.

## How a game works

A game is a run of rounds. Win four and the server room opens. Lose three and EON wins.

- **Assault** (most rounds): EON strikes consoles all over the base at once. Run to one and beat it by hand before its clock runs out. Hold until the last wave, then stop that together.
- **Case** (one a game): clues are split over the five stations. Find EON at the table, then run to where it came in and shut it out.
- **Plant** (after two wins, two or more players): part of the team drives out while the rest hold the other half of the clues.
- **Sortie** (once in the first assault, up to twice in later ones): somebody drives out over a trench to fetch a rocket part while the rest hold. Fuel, guidance and keys each change the rocket. All three give the last flight an extra mistake; fewer than two make it short and rough.
- **Finale**: cut the core's cables in order, reach the rocket, and finish it in orbit.

### The four phases

Every assault and case climbs through Probe, Pivot, Override and Lockout. The bar at the top, the lights, the hum, the music and the edges of the screen all change with each step.

### The three systems

| | Beat it | Give it up (quick, but it costs) | If EON takes it |
|---|---|---|---|
| **Power** | Balance the breakers | Shed the load: the lights go out | Every new clock is shorter |
| **Water** | Wind the valves shut | Shut the main: the base overheats | The base slowly drains |
| **Silos** | Pull the live cables, lock the doors | Cut the links: no alarms or markers | False alarms |

A taken system can be won back at its console. If EON holds all three, the round is lost. Blocking an address at the table only buys a few seconds, less each time.

Some strikes need two people: two keys held together, or a device that one player sees and another has the page for.

All timings and distances are in `src/shared/Config.luau`.

## Working on the game

[Rojo](https://rojo.space) syncs these files into Roblox Studio.

1. Run `rojo serve` in this folder.
2. In Studio, open the Rojo plugin and click **Connect**.
3. Edit scripts here, not in Studio.

To build a place file: `mkdir -p build && rojo build -o build/rogue.rbxl`

## What changes from game to game

- **Story** (`Story.luau`): one of four secret storylines, found in papers and logs, with six endings.
- **Takeover** (`Takeover.luau`): EON takes news, messages, locks, power, machines, then everything.
- **Balance** (`Balance.luau`): gives each team more or less time. It never changes the clues.
- **EON's lines** (`EonMind.luau`): written live by Roblox's language model. It only talks, and the wall marks the line as AI-generated. If the model fails, a written line is used.
- **Items and locked stores** (`Items.luau`, `Doors.luau`): new hiding spots each game. Three tools open the stores, each store holds a repair kit, and one hides the drive for the best ending.
- **Hazards** (`Hazards.luau`): fire, drones, a siege at the garage door, a fuel cell and a flood in the water room (`WaterRoom.luau`).
- **Twists** (in `init.server.luau`): each assault is about one kind of trouble, with its own opening scene.
- **Duties** (`Duty.luau`, `DutyHud.luau`): each player gets one thing to do, where and who but never how. The lamps by the right doorway swell twice. There is no trail.
- **Errands** (`Errands.luau`): short jobs outside between assaults: floodlight masts, a supply crate, the roof dish, the yard gate. Each helps in the next assault.
- **Rewards** (`Upgrades.luau`): after a win the crew picks one of three upgrades.

## Testing shortcuts (Studio only)

Set these attributes on Workspace:

- `SkipTo`: `Assault`, `Case`, `Plant`, `Trap`, `Finale` or `Launch`, before play
- `SkipCase`: `Win` or `Lose`, during a case or an assault
- `Strike`: the name of a mini game starts it now, `Hold` clears them and stops new ones. `StrikeLevel` is 1 to 5
- `TakeoverSpeed`: for example 8
- `Hazard`: `Fire`, `Drones`, `Siege`, `Cell`, `Flood`, `Eye`, `Cable` or `Gale` starts it now, `Hold` stops new ones
- `Errand`: 1 masts, 2 crate, 3 dish, 4 gate, starts it now
- `Duty`: `Off` stops the duties and the voice of command
- `Move`: the name of a body move (`src/shared/MoveData.luau`), for example `PullOut`: everyone does it for a few seconds
- `Twist`: for example `SIEGE` or `HIGH WATER`, before an assault
- `Sortie`: 1, 2 or 3 starts that drive now (fuel, guidance, keys)
- `RocketParts`: 0 to 3 puts that many parts aboard the rocket
- `Hunt`: true before play goes straight to the hunting day (`docs/HUNT_DAY.md`). During it: `HuntTrace` = 4, 8 or 12 dots, `HuntCall` = `True` or `Fake`, `HuntBase` = 1 to 100

The car, rocket, crew, prop and material sources are in `assets/`.

## Published game

- Experience "Rogue": place `88772343993400`, universe `10793089246`. Private: only invited testers can play.
- To update it: build `default.project.json` to `build/rogue.rbxl`, open that in Studio, then File > Publish As, pick Rogue, and overwrite its start place.
- The car and rocket meshes come from `assets/roblox_ids.json`. After changing that file run `python3 tools/make_models.py`.

## Two-player test

Open a build of `test.project.json` and run this from Edit with plugin rights:
`game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, "TwoPlayers")`. It plays a whole game and gives back a report.
