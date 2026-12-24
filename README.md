# Rogue

A co-op Roblox game for 2 to 8 players. Run a command base and stop a rogue AI.

## Folders

- `src/server`: runs on the server. Decides the attack, timer and result.
- `src/client`: runs on each player's device. Shows the game.
- `src/shared`: used by both.
- `audio`: Rogue's own sounds, made by `tools/render_audio.py` and `tools/render_effects.py`.
- `default.project.json`: tells Rojo where each folder goes in Roblox.

## How a game works

EON, a rogue AI, runs from a machine hidden somewhere outside. The crew hunts it. Win three hunting days and the rocket is ready for the last night. Lose two and EON has the base.

- **Trace:** alarms go off at consoles all over the base. Each one beaten adds to the trace, a quick one twice.
- **Choose:** once EON is found, drive out now and pull one plug, or hold out for two or three while it hits harder.
- **Strike:** over the trench, past the guards, pull the plugs, bring the core home. The ones who stayed keep the base standing.
- **Doubt:** command calls with help. Some of the calls are EON. The big wall says which.
- **Four kinds of day** (`HuntDay.luau`): the plain hunt, the cut line, the EON that keeps moving, and the one that breaks in.
- **The last night** (`LastNight.luau`): one copy is left in one of five satellites. Some fly the rocket, some hold the base and rule satellites out.

What goes from day to day: systems EON still holds, a worn base, rocket parts, and rewards after a win. `docs/HUNT_DAY.md` has the rules and who sets what.

| File | What it is |
|---|---|
| `src/shared/Campaign.luau` | a whole game, as rules |
| `src/shared/HuntDay.luau`, `LastNight.luau` | one day and the last night, as rules, with every number to tune |
| `src/server/Game.luau` | plays a game from the opening to the ending |
| `src/server/Hunt.luau`, `Sortie.luau`, `Nest.luau`, `Line.luau` | a day at the base, the drive out, the guards and the machine, mending the line |
| `src/server/Crisis.luau`, `Hazards.luau` | the alarms at the consoles, and trouble in the building |

## Working on the game

[Rojo](https://rojo.space) syncs these files into Roblox Studio.

1. Run `rojo serve` in this folder.
2. In Studio, open the Rojo plugin and click **Connect**.
3. Edit scripts here, not in Studio.

To build a place file: `mkdir -p build && rojo build -o build/rogue.rbxl`

## What changes from game to game

- **The days** after the first come in a new order, with EON hidden in new places and new names and words on the wall.
- **Story** (`Story.luau`): one of four secret storylines, with six endings.
- **EON's lines** (`EonMind.luau`): written live by Roblox's language model. It only talks, and the wall marks the line as AI-generated. If the model fails, a written line is used.
- **Items and locked stores** (`Items.luau`, `Doors.luau`): new hiding spots each game. Three tools open the stores, each store holds a repair kit, and one hides the drive for the best ending.
- **Rewards** (`Upgrades.luau`): after a win the crew picks one of three upgrades.

## Testing shortcuts (Studio only)

Set these attributes on Workspace. Before play:

- `Hunt` = true: skip the menu
- `HuntKind` = `First`, `Silence`, `Runner` or `Siege`: skip the opening, and what the next day will be
- `HuntNight` = true: straight to the last night
- `Menu` = true: the menu in a test build

While it runs:

- `HuntSkip` = `Win` or `Lose` ends the day. `Copy`, `Switch`, `Gone` or `Base` ends the last night
- `HuntTrace` = 4, 8 or 12 dots, `HuntCall` = `True` or `Fake`, `HuntBase` = 1 to 100
- `Strike`: the name of a mini game starts it now, `None` clears them. `StrikeLevel` is 1 to 5
- `Hazard`: `Fire`, `Bomber`, `Spy`, `Siege`, `Cell`, `Flood`, `Eye`, `Cable` or `Gale` starts it now
- `Move`: the name of a body move (`src/shared/MoveData.luau`), for example `PullOut`
- `RocketParts`: 0 to 3 puts that many parts aboard the rocket

The car, rocket, crew, prop and material sources are in `assets/`.

## Published game

- Experience "Rogue": place `88772343993400`, universe `10793089246`. Private: only invited testers can play.
- To update it: build `default.project.json` to `build/rogue.rbxl`, open that in Studio, then File > Publish As, pick Rogue, and overwrite its start place.
- The car and rocket meshes come from `assets/roblox_ids.json`. After changing that file run `python3 tools/make_models.py`.

## Two-player test

Open a build of `test.project.json` and run this from Edit with plugin rights:
`game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, "TwoPlayers")`. It plays a whole game and gives back a report. `"Crews"` in its place, with `Menu` = true on Workspace, goes through the menu.
