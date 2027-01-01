# EON moves and hides all over the map

Samuel, Dec 24, 2026: "Eon continues to move around the map and hide in different data centers computers etc." And: "Finding and getting plugs needs to be hard and different each time. Not just holding e."

**Done and live since Dec 24** (the Mac joined it and added four places in the south). How it hides and what gives it away is newer: `docs/EON_TRICKS.md`. What follows is the plan from Dec 24, and its state and numbers are of that day.

**Half done, and paused by Samuel** (Dec 24, 12:03 PM: "Okay we can pause the duet work and pass it back to Claude code"). Branch `cloud/eon-moves`, from `cloud/hideouts` 35f4df2.

**The game does not use it yet.** The rules are written but switched off: nothing passes `net = true` to `HuntDay.new`. The buildings are written but nobody calls `HideSites.build`. The only thing that differs in the game today: 9 patches on the wide map have no trees or solar panels, because places go there. Never run in Studio, no pictures made, no OK to publish, nothing uploaded and nothing needs to be.

## The plan

**Places.** Twelve: the three big hideouts with their missions, and nine small ones where one plug is all there is to pull.

| This side of the water, no jump | Over the river | Over the canal |
|---|---|---|
| TOWN HALL, PUMPS, LOOKOUT, TUNNEL, SOLAR | CROSSING (signal box), FERRY | DATA CENTER, DAM |

**How it moves.** It stays 75 seconds in a small place and 95 in a big one (20 more alone, 0.6 times that on the Runner day), then goes to one nearby that it has been to least. With two plugs in reach it goes to a big one and digs in. After a trip to a small place it hides in a big one, and the other way round, so crews that go for one plug still meet the missions. The first day of a game starts in a small place near home.

**The clues.**
1. **Circle.** The trace puts a red circle on the big wall and EON is always in it. Each dot makes it smaller: at the first notch it holds about three places, at three notches one. When EON moves the circle grows again.
2. **Sound.** A quick win or a call judged right: something is heard on the line (water, bells, wind, a hum, engines). Few places in one circle sound alike. On day 1 the wall crosses out the others, later the crew does it.
3. **Red line in the sky** from the old place to the new one, and command says which way it went.
4. **Lights.** Out there the right place has red windows, a blinking red lamp high up and smoke. The others are dark and shut. Whoever gets near has found it.

**The small job.** Each small place has a mast, and EON starts to send itself out through it when somebody comes near. Ram the mast with the car, or shoot it (5 bullets), within 15 seconds (20 alone). Then one or two guards and one plug. Too late, and it runs to the next small place on the same side of the water, named out loud, and the crew goes straight on. At most twice a trip, then it is stuck.

**So no trip is for nothing:** on a strike it only moves on the same side of the water, it stays at least 60 seconds after they leave, a big place waits for them, and every move is said and seen.

## What is written

| File | State |
|---|---|
| `src/shared/HidePlaces.luau` | The nine small places as numbers. **To add one:** a line in `LIST`, and a function with the same `look` in `LOOKS` of `HideSites.luau` |
| `src/shared/Search.luau` | Moves, circle, sounds and all their numbers, for all twelve places |
| `src/shared/Catch.luau` | The rules of the mast |
| `src/shared/HuntDay.luau` | Uses them with `net = true`: new `seen`, `ran`, `setMoving`, `isSmall`; effect `Moved`; `day.sites`, `isKnown`, `fix`, `heard`, `runs`; `view` gives `net`, `fix`, `heard`, and `place` only once it is known. Without `net` it plays as before |
| `src/shared/MapPlan.luau` | No trees or solar panels where a small place stands |
| `src/server/HideSites.luau` | Builds the nine places, their lights, shutters and masts, and the line in the sky. About 600 things in all. It has only been built once in the pretend Roblox, without an error. Nobody has looked at it |

The tests that were there before pass: 768 on the old map, 771 on the wide one.

There are **no tests of the new rules yet**, and the spots of the places were chosen from a plan of the free ground, not checked against everything solid.

## What is next, in this order

1. **`tests_pure/hide_places.spec.luau`:** nothing solid in a bay, on a wall, under a guard's flight or at a mast, and no place on a road or a runway. `map.spec.luau` has all of it for the big ones. Unsure spots: the DAM (edge of the map, a container close by), the CROSSING (between the train and the convoy's east stand), the DATA CENTER beside the old PowerPlant hall, which `map.spec.luau` does not count as solid.
2. **`src/server/Catch.luau`,** a mission as in `Mission.luau`: `HideSites.mast`, `Sidearm.track` on `MastHead`, ramming by the car's distance and speed, `HideSites.fell`. `Hideouts.words` and its `Kind` need a "Catch": BREAK THE MAST and the seconds.
3. **`Sortie.luau`:** a site "NEAR" without water; the machine at the small place (`Nest.build` takes a `stand`); while the place is unknown, the marker at the middle of the circle and all near ramps up, not only the right one; going on without going home after `ran` or a `Moved` with `isOut` (keep who is out, `hasLeft`, `isArmed`); the ramp to take by `HidePlaces.bank`.
4. **`Hunt.luau`:** `net = Config.WideMap`, `HideSites.show` and `beam`, `HideSites.isSeen` to `HuntDay.seen`, and the brief of a mission only once the place is known, or it gives it away. `HideSites.build` with the ground, in `Sortie.build`.
5. **`HuntHud` and `HuntWall`:** the circle, small places as dots with names only inside it, what was heard. `HuntHud.marks` reads the three of `HuntDay.SITES` today.
6. **`tools/simulate_hunt.luau`:** a crew that searches. It reads `HuntDay.SITES[day.site]`, which must become `day.sites[day.site]`. Every number above is a first guess until then.
7. Pictures of the places and of the wall during a search, a Studio file, a play list in `HANDOFF.md`.

## How it joins the others

- **`cloud/plug-fights`** owns what happens to the plugs. A small place is the same machine from `Nest.luau`, so its fights should work there. It renames the plugs to Strike, Radar and Comms; nothing new here names them.
- **`cloud/hideouts`** will clash in `HuntDay.luau` only: `hide`, `trace`, `step`, `leave`, `home`, `view`.
- **`cloud/own-look`** changes `Country.luau` and `World.luau`. This does not touch them.
