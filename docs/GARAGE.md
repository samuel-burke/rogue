# The garage by the base: walk in, drive in, pick your vehicle

Written in the cloud on Dec 31, 2026 for the Mac. Branch `cloud/garage`, made from `cloud/salvage-and-cases`. It goes on top of your live version (6c3752f and later), where the vehicles are. It leaves `client/Menu.luau` and the driving buttons alone. **Nobody has seen it in Studio yet.**

## What Samuel asked for, in order
"Should I allow players to spawn their vehicle?", then "there can just be a garage at base to spawn Cars", "No button needed", "Walk into garage and spawn car", "Garage can fix car if you wait a few seconds", "Or drive into it".

## How it plays
- **Walk in** and a short list opens at the side: what you have earned, and the next one with how far it is. Pick one, and it stands in a free bay, its nose to the road, with your paint on it. The list goes away by itself. Outside the garage there is nothing of it on the screen.
- **Drive in** and stop. What stands still in a bay is mended, 10 seconds from a wreck to as new, half of that for half. Sparks, a ratchet and an amber strip over the bay. The vehicle itself goes from smashed to dented to whole, as its `Hull` rises.
- **Swap at the wheel:** the same list opens when you stand still. The new one takes the bay of the old one, and everybody aboard goes along as far as it has seats. The rest stand beside it.
- **One out for each player.** Picking another one puts the first away, wherever it is, if nobody is in it.
- **It remembers its damage** when it is put away. Only mending helps.
- **A wreck left out there is gone until the next day**, and so is one the river took. Then it is back at half. Mended under its own hood first, it is no wreck.
- The army truck, the town's four cars and the roadster stand where they always did, are free or locked as before, and are mended here too.

## Choices made here
| Question | Answer | Where |
|---|---|---|
| Where it stands | Out of the gate and to the right, in the place of the lot's first row. The Mac found that ground to be clear of landings | `GarageRules.EAST`, `SOUTH` |
| A new building? | Yes, a simple one: a roof on posts, two end walls, a low wall behind, six bays of 16 by 28 studs. The base is not touched | `server/GarageHall.luau` |
| How long it remembers | Through all days of one game. A new game starts with everything whole. Not in the save | `server/Garage.luau` |
| It leaves halfway | It keeps what it got | |
| A wave is on | Mending goes on. A hit stops it for 3 seconds | `HIT_PAUSE` |
| Somebody else is in your other vehicle, or the core is on it | You cannot take a new one until they are out, or it is unloaded. The list says so | |
| Your other one is in the river | Wait until the river is done with it | |
| Six bays, up to twelve players | They are for coming and going. One that stands in a bay with nobody near for a minute is put away. All full: NO BAY IS FREE | `LEFT_IN_BAY` |
| Left behind out there | Put away after a minute with nobody alive within 350 studs | `LEFT_OUTSIDE` |
| Its player leaves the game | It stays while a friend is in it, then it is put away | |
| Joining in the middle | They walk in like everybody else | |
| Frame rate | At most one for each player, where the lot has sixteen all the time. One that is put away is out of the world and used again | |
| A gamepad | The list has the selection, A picks, B closes | |
| Closed it too early | Three desks at the back open it again | |

The time a repair takes is one line: `GarageRules.MEND_SECONDS`.

## The files
New, take them as they are: `src/shared/GarageRules.luau`, `src/server/Garage.luau`, `src/server/GarageHall.luau`, `src/client/Garage.luau`, `tests_pure/garage.spec.luau` (24 tests).

**Do not take anything else from this branch.** Its `Cases.luau` and `Rewards.luau` are older than yours: the legendary odds of 3 in 100 and your eleven fixes are only on the Mac.

### The hooks
Four of them by patch: `git diff origin/cloud/salvage-and-cases origin/cloud/garage -- src/server/VehicleHull.luau src/server/CarDamage.luau src/server/init.server.luau src/client/init.client.luau > /tmp/garage.patch`, then `git apply --3way /tmp/garage.patch`. What they are:
1. **`server/VehicleHull.luau`**: a new function `VehicleHull.mend(model, amount)`, next to `hit`.
2. **`server/CarDamage.luau`**: a new function `CarDamage.mend(amount)`, above the local `mend`. The same for the roadster, dry and with its thrusters lit from 60.
3. **`server/init.server.luau`**: `local Garage = require(script.Garage)`, and `Garage.build(round)` after `Range.build()`, before `Surfaces.dress`.
4. **`client/init.client.luau`**: `require(script.Garage).start(round)` right after the line for `Rewards`.

Two by hand, because you have changed those places:

5. **`server/Truck.luau`, `Truck.add` and the type `Handle`**: one more function on the handle, `home = function(at: CFrame) self.spec.start = at end`. If `TownCars.addKind` gives two vehicles of a kind the same `spec` table, clone it there first. Your `Nearby` attribute in `checkEmpty` is used as it is.
6. **`shared/Config.luau`**: `TestLot = false`. That is the switch: true brings back the lot with one of everything and takes the garage away.

It uses `TownCars.addKind(kind, parent, at)`, `TownCars.join` and `TownCars.all()` as they are on the Mac. A kind whose model is missing says NOT HERE YET.

## To look at in Studio
1. The building: nothing in it or in its way, trees gone, both signs to be read, the light at night. It is about 60 plain parts. `docs/garage.jpg` is how it should look (a drawing, in which each vehicle shows few of its wheels).
2. The Bulwark, the Goliath and the Longhaul come out forward and go in again between the front posts. Their doors open in the bay.
3. The camera at the wheel in there, going in and coming out. The wall behind is only 3 studs high for it.
4. Walk in: the list, the mouse free, a pick, the vehicle, its paint. At the size of a phone too, and with a gamepad.
5. Hurt one (`Hull` is only shown, so drive it into something or call `VehicleHull.hit`), drive in and wait. Smashed, dented, whole. Is 10 seconds right?
6. Swap at the wheel, alone and with somebody beside you.
7. Put one away and take it again: lamps, doors, wheels, the gun and its heat, the engine's sound and the camera all work on one that was out of the world. Clients see it go and come back as they do with streaming.
8. The same kind twice at once, if two players can be had.
9. A core home on a garage vehicle. It counts through `TownCars.join`.
10. The full tests. Here the older ones gave the same result as before, with a stand-in for Lune. `garage.spec.luau` uses simple vehicles of its own under the real `Truck.luau`: if yours wants more in a `spec` than it gives, add it in `standIn`.

## Left out on purpose
- No garage for the roadster: there is one of it for all (`Car.luau`), and it stands by the base.
- No model of the building yet.
- Nothing in the save. If Samuel wants damage to last from one game to the next, it goes in `RewardStore`.
