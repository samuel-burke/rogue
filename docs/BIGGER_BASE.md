# The bigger base

Samuel chose this on Dec 23, 2026: "I want the basement" (5:44 PM), then "Build it" (5:59 PM). The yes covers the basement, the pole, the control room on the roof and the tower mission. It is not a yes to publish.

**All numbers are in `src/shared/Base.luau`**, with 22 checks in `tests_pure/base.spec.luau`. Build from that module, not from this page: `Base.Rooms`, `Base.Doors`, `Base.Flights`, `Base.Pole`, `Base.Consoles`, `Base.Burns`. If a wall has to move, change the number there and run `lune run tests_pure/run base`. It says what no longer fits.

**The switch is `Config.BiggerBase`**, off for now. Off, the game plays as before, so this branch is safe to merge at any time. Everything below is built behind it.

## The levels

```
 roof  27   CONTROL (glass, around the ladder)          AVIATION, RELAY
 hall   0   COMMAND (as today)                          SILOS, DOORS
-20        POWER | COOLING | WATER | FOOD               POWER FUSES | COOLANT | WATER | FOOD AIR
```

| Room | Free space inside: x | z | y |
|---|---|---|---|
| CONTROL | 20.5 to 41 | 8.5 to 33 | 27 to 38 |
| POWER | 15.5 to 42 | -4 to 28 | -20 to -2 |
| COOLING | -8 to 14.5 | -31 to 20 | -20 to -2 |
| WATER | 15.5 to 41 | -31 to -5 | -20 to -2 |
| FOOD | -36 to -9 | -31 to -4 | -20 to -2 |
| Main stairs (the old water room) | 42.5 to 68 | -3 to 23 | -20 to 18 |
| Back stairs (behind the hall) | -42 to 3 | -45 to -35 | -20 to 11 |

- **Main stairs:** in by today's water room door. Down 13 studs east to a landing at x 60 to 68, y -10, then 13 back west at z 9.5 to 16.5. Out through the power house's east wall.
- **Back stairs:** a new doorway at x -39 to -32 in the hall's back wall, in the place of one `BackPanel` (`Decor.dressEndWalls`). One flight east, 24 long and 20 down, then through at x -4 to 3 into the cooling hall. Only the top end stands above the ground and needs a roof.
- **The pole:** at x 23.5, z 25.9, through a 3.6 stud opening in the roof and in the hall's floor. Down only.
- Doorways in the basement are 7 wide and 9 high.

## What the desks do now

The five desks in the hall stay where they are, for the cases, the cutscenes and one person who calls the shots. They are only read. The fighting happens at the consoles in `Base.Consoles`. WATER has worked like this all along.

## Running times from the command table

| To | By pole | By stairs |
|---|---|---|
| Power, Fuses | 3.0, 2.8 s | 4.5, 4.4 s |
| Coolant | 3.7 | 5.8 |
| Water | 5.2 | 6.0 |
| Food, Air | 5.2, 5.7 | 5.6, 6.1 |
| Aviation, Relay (up the ladder) | | 4.2 |

Two times are guesses, and Studio should correct them: the slide (`studs = 24` on the two pole doors, 1 second a floor) and the ladder (`studs = 56`, 2.3 seconds). Studs are seconds times 24.

## Trouble has a reason and a room

- **Fires only start at something that failed** (Samuel, 6:00 PM: "I don't like the fire spawns right now unless there is a legit reason. Fried server power surge etc."). `Base.Burns` has, for each console, what burns when its strike is lost and where. There are no loose fire spots, and no fire in the water room.
- Flood: the water room. Siege, fuel cell, searchlight, loose cable and gale: the command room, one at a time. Drones: outside only.
- EON goes for a few areas at a time: 2 for a lone player, 3 for two, 4 for three or four, all 6 from five on. The live ones will be on the round as `Fronts`. Two things in a room at most, strikes and accidents together (three in the command room from seven players on).

## Who builds what

The cloud wrote all of it. Claude Code merges, walks it in Studio and fixes what looks wrong: CC15 in `docs/PARALLEL_PLAN.md`.

| Piece | Where |
|---|---|
| Rooms, stairs, pole, doors, lamps, what stands in the rooms | `server/Basement.luau` |
| Openings in walls and ground that were there already | `server/Cut.luau` |
| The water room, moved by `Base.WATER_SHIFT` | `server/WaterRoom.luau` |
| Glass room on the roof | `server/ControlRoom.luau` |
| Comms tower and its road | `server/CommsTower.luau` |
| Sliding down | `client/PoleSlide.luau` |
| Consoles, live areas, clocks | `server/Crisis.luau` |
| Dead air | `shared/DeadAir.luau`, `server/DeadAir.luau`, `client/DeadAirHud.luau` |

## Not seen by anyone yet

Everything was tested in a pretend Roblox: sizes, ways, clocks and rules. How it looks, how bright it is, how the pole feels and how the stairs treat the camera can only be seen in Studio.
