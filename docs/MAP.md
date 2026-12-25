# The map: the country around the base

Samuel, Dec 24, 2026: "Can you start working on the map?" Read as the world outside the base, where the hunting day drives through.

**On in the joined version** (`WideMap` in `default.project.json`), off without it: `Config.WideMap`. It turns itself on in a place file that has the attribute `WideMap` = true on Workspace, so nothing in the code has to change to play it. With it off, the outside is exactly what it was. It does not touch the inside of the base and works with `Config.BiggerBase` on or off.

**Nobody has seen it in Roblox.** The pictures are drawn in Blender from the parts the server builds.

## Why

The old ground was flat and empty, every hideout was a few seconds away, and there was one way in. So the drive had no choices in it and the fight had no approach. Now:

| | The jump | The way round | Once there, up high |
|---|---|---|---|
| **DEPOT** (west) | Down the main street of Hollis, over the river: 499 studs, about 5 s | Mill lane, the mill bridge, behind the freight train: 971 | The roofs of the train, with crates to crouch behind |
| **STATION** (south west) | The forest road, over the river: 700, about 10 s | The mill bridge, then behind the three dishes: 1,065 | The roof of the station house |
| **PLANT** (east) | The bridge EON blows up: 463, about 5 s | The tunnel, the solar field, the dam road: 981 | A steel walkway over the switchyard |

- **The jump** is short and lands in the open, in front of the guards.
- **The way round** costs 4 to 8 seconds more each way. It ends behind the machine, whose racks stop the guards' lines. It is also a second way home with the core, and the only one for the truck and for people on foot.
- **Walls:** six at each place instead of three, never more than a short run apart, from the landing to the plugs.
- **Landmarks** can be told apart from the garage: a crane and tanks, white dishes, cooling towers with steam and red lamps. Signs at every fork say which way.
- **Roofs over the road** (`MapPlan.isCovered`): in the tunnel and on the mill bridge a drone has no room above or beside the car. They come in behind it, one after the other down the middle, drop nothing and ram nothing, and strike again a second after they are out (`MapPlan.through`, `Sortie.luau`). Those that cling still can. No new ones start while the car is in there.

## Where what is

| File | What |
|---|---|
| `src/shared/MapPlan.luau` | Every number: roads, water, jumps, houses, hills, places, trees. Change the map here |
| `src/server/Country.luau` | Builds it from Parts and models that are uploaded already |
| `src/server/Land.luau` | Hills and water in Roblox terrain, from `MapPlan.height` |
| `src/server/SortieSites.luau` | `wideSites`: trenches, ramps, the bridge that is blown, at the new places |
| `src/server/SiloField.luau` | The missile field inside the launch site's loop, from `MapPlan.SILOS`: silos 07, 08 and 09. `src/client/SiloFx.luau` moves and lights it by the round's `Silo` attribute (`src/shared/Silo.luau`). Its models are in `assets/silo` |
| `src/server/Outside.luau`, `World.luau`, `LaunchSite.luau` | Each has a branch for the switch: larger ground, a larger ring of far towers, no barriers round the launch site |
| `src/server/Nest.luau` | Takes the machine's place and walls from `MapPlan.PLACES` |
| `tests_pure/map.spec.luau` | Nothing solid on a road, a runway, a guard's flight or in front of a film camera; ground everywhere but over water; no gap longer than a jump |

`ROGUE_WIDE=1 lune run tests_pure/run` runs all the other tests on this map.

To see it: `lune run tools/preview/map_plan /tmp/plan.json` and `python tools/preview/map_plan.py /tmp/plan.json out.png` from above, `tools/preview/country.luau` with `rooms.py` for views from the ground.

## With the new driving (`docs/DRIVING.md` on `cloud/driving`)

`lune run tools/simulate_map` drives that branch's own car rules over this map. It needs that branch merged.

| Trench | On the gas | With the boost |
|---|---|---|
| DEPOT, 44 | lands at 63 | 141 |
| STATION, 60 | lands at 89 | 163 |
| PLANT, 56 | lands at 89 | 163 |

- 250 studs past every lip are free, in both directions, for the longest flight and the stop. At the depot that is a level crossing through the train.
- The corners have a radius of 48 to 66. A careful driver takes the way round in 12 to 13 seconds.

## The hunt's numbers

`ROGUE_WIDE=1 lune run tools/simulate_hunt` adds 8 seconds a strike for the longer road. Somebody new and alone wins 50 / 55 / 22% going for 1 / 2 / 3 plugs, against 56 / 58 / 23% before. The shape is the same, so no rule was changed.

The ordinary rocket part runs get 25 seconds more (95, 110, 100).

## For the three missions (Dec 24, `docs/HUNT_DAY.md`)

- **The depot road goes round now.** Its west end was a dead end by the sheds. It runs on to x = -654 and back along a new **Yard road** at x = -424, so a truck can keep going: `MapPlan.CONVOY` is that ring. One container moved for it.
- **`MapPlan.STANDS`:** the two places the hauler can stop, with walls of their own. The wall at the car's side is left out until it stands.
- **`MapPlan.LAMPS` and `LAMP_MASTS`:** the three search lamps at the station and the walls' shade between them.
- `tests_pure/map.spec.luau` checks that nothing solid stands on the convoy's lane, at the stands or under a mast.
## How it is made to look

The whole look is parts in `Country.luau`, 3,859 of them (3,292 before the houses, cars and trees were made real; the limit in the tests is 3,992). With the eleven models it is 3,268, and 24 fewer in all than before.

- **Houses:** one box round the whole house makes a course on all four sides, one pier serves all floors, and the ends have few windows. So depth costs little. A window is a frame and two panes, or boards. Shops have a glass front between posts, sheds have shutters and a low gable.
- **Trees:** a `CornerWedgePart` is a pyramid with its point over one corner. Stood up, it is a tier of boughs. Five tiers by a road, three on a hill, and every ninth tree is dead.
- **Cars:** two unseen blocks to bump into, and a saloon, a pickup or a van round them.
- **Painted steel** uses `ArmorPaint`, the surface the props have.
- What is solid is checked against a sum in `tests_pure/map.spec.luau`, so the look can change and the drive cannot.

## Built in Blender: `assets/industry` (RogueIndustry) and `assets/town` (RogueTown)

One script makes both: `assets/industry/build_industry.py` (its head says how). Until they are uploaded the parts above are what stands there. With them the solid parts stay where they are, unseen, and the decoration round them is not built.

- **Industry**, two atlases (`Industry` for the bridges, `Industry2` for the rest; `atlas` of each prop in parts.json): torn road ends, abutments, the fallen spans and pier, rocks of the bank, the jump ramp, the whole bridge, oil tanks, pipes, water tower, cooling tower, tunnel, mill bridge, dam.
- **Town**, one atlas: bays of brick, cast panels and sheet steel that `server/Facade.luau` lays on the plain boxes (houses, the station's house, the hideouts, the Power Plant's hall), and poles, sign frames, solar tables, wagons, the crane, the switchyard, jetties and cover walls.
- A bay stands 0.45 out from the wall that is felt. The block has the attribute `Clad`, which `Fixtures.luau` asks before it hangs a switch there.
- `ROGUE_MODELS=DIR lune run tools/preview/country` and `tools/preview/rooms.py` show the country with them, atlas and all.

## Not made, worth asking for

- **Eleven models** (`assets/country/country.glb`, key `RogueCountry`, list in `docs/MODELS.md`). They need an upload. Until then `Country.luau` and `World.luau` build the same things from parts, and take each model by its name as soon as it is there.
- **Drones should let go under a roof.** `MapPlan.isCovered(x, z)` says where. The chase in `Sortie.luau` belongs to the driving work and does not ask it yet.
- River and wind sounds. There are none for the new places.
