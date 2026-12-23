# Rogue

A co-op Roblox game for 2 to 4 players. Run a command base and stop a rogue AI.

## Folders

- `src/server`: runs on the server. Decides the attack, timer and result.
- `src/client`: runs on each player's device. Shows the game.
- `src/shared`: used by both.
- `audio`: Rogue's own sounds, made by `tools/render_audio.py`.
- `default.project.json`: tells Rojo where each folder goes in Roblox.

## How a round works

1. **Order** (from the second round on): Command asks for a roof antenna. Sometimes the AI sent that order. Compare the roof panel with the line directory at the base before you plug anything in.
2. **Case**: an attack hits, and its clues are split over all five stations. The team shares what they find, works out the answer, and one player blocks it at the table. The solution is shown afterwards.

Solve three cases and the server room opens. The core has five cables to cut in the right order, and each station holds one fact about it. Lose three cases and the AI wins.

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
- **Items, doors, robots** (`Items.luau`, `Doors.luau`, `Robots.luau`): new hiding spots and a new robot sense each game.

## Testing shortcuts (Studio only)

Set these attributes on Workspace:

- `SkipTo`: `Plant`, `Trap`, `Finale` or `Launch`, before play
- `SkipCase`: `Win` or `Lose`, during a case
- `TakeoverSpeed`: for example 8
- `RobotSense` (`Sound`, `Light`, `Signal`), then `RobotCount` (0 to 3)

The new car and rocket models are in `assets/`. They still have to be imported into Roblox.

## Published game

- Experience "Rogue": place `88772343993400`, universe `10793089246`. Private: only invited testers can play.
- To update it: build `default.project.json` to `build/rogue.rbxl`, open that in Studio, then File > Publish As, pick Rogue, and overwrite its start place.
- The car and rocket meshes come from `assets/roblox_ids.json`. After changing that file run `python3 tools/make_models.py`.

## Two-player test

Open a build of `test.project.json` and run this from Edit with plugin rights:
`game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, "TwoPlayers")`. It plays a whole game and gives back a report.
