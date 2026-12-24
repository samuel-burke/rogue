# Own look: handoff to Claude Code (Dec 24, 2026, 1:15 PM)

Samuel, 12:03 PM: "Okay we can pause the duet work and pass it back to Claude code". The cloud work on this stopped here. Branch `cloud/own-look`, on top of `cloud/hunt-only` (f9b32a0).

787 checks pass, and both places build. **None of it has ever run in Studio.** No OK from him to publish or upload anything. What changed, the off switches and the Studio play list are at the top of `HANDOFF.md`.

## What he said, in order

- "Parts of the game still feel/look very robloxly. I don't want that feel." "I think the bocky characters are fine."
- "The silo computer in the office. The missing chunk of road"
- On the pictures: "Silo console looks much better." "Map too."
- "Things like the silo command change are great. I want more changes like that to give the game more realism."
- On the other four desks: "They keyboards need to be fixed in maybe blender or something." "Just the bumps no letters needed."

## Done

- Everything in the table at the top of `HANDOFF.md` (tag `own-look-v1` was made only in the cloud copy; the commit is 96e9026).
- After that: one real cabinet beside POWER, WATER, FOOD and AVIATION (`src/server/StationDecor.luau`), and the glowing strip on each desk is dark unless EON has the system (`Lights.luau`, `Decor.luau`, `Room.luau`). About 150 more parts in the hall.
- `src/server/Fittings.luau`: the kit those cabinets are made of (alarm board, gauge, pen recorder, switches, phone, binders, notices, plates, conduit). Use it for every other room, so they match. The SILOS desk is the look he likes.

## Half done: the keyboard

- Model: `assets/desk/build_desk.py` makes `desk.glb` and `parts.json` (Keyboard, 2,308 triangles, 104 separate caps in real rows). First render only: `Keyboard model, unfinished.png` in the project's own-look folder.
- **He wants the bumps only, no letters.** So nothing has to be printed on it. `keys.json` and the words in `ROWS` are only there to lay out the rows, and the notes in the script about a `Keyboard.luau` that prints letters are out of date: that file was never made.
- To fix in the model: the green tray comes up through the dark plate between the keys. Lower the top of the `Body` profile inside the rim by about 0.03, or make the `Plate` thicker. The gold caps could be duller.
- The game does not use it yet. `readableKeys` in `Decor.luau` still puts a plate **with letters** over the keyboard that is part of the StationConsole model. That plate has to go: under it are the model's own 44 plain caps.
- Quick version with no upload: remove `readableKeys` and see how those 44 caps look in Studio. Lighter caps may be enough.
- With the model: add `"RogueDesk": "desk"` to `SETS` in `tools/make_models.py`, place it with `Props.place("Keyboard", parent, base * CFrame.Angles(0, math.pi, 0))` when `Props.has("Keyboard")`. **It has to be uploaded, and he has not said yes to that.** Its origin is the desk's own, on the floor.
- The preview pictures may show print on the top face of a part turned by 90 degrees, so the "number pad" he saw may only be in the picture. Look in Studio.
- He may also mean the small parts beside it (trackball, dials, switches). They are part of StationConsole and were not touched.

## Not started

1. **Rooms:** basement power room, cooling, water works, food store, stairs, server room.
2. **What he opens and drives:** car and truck dashboards, doors and readers, signs, gun rack, the glass control room, uniforms.
3. **Mini games' look:** to match the station screens (`StationScreens.luau`), with rules, sizes and timing as they are. Make no pictures of the two-player ones.

For these there are only preview tools:
- `world.luau` now paints small print too (`painted.luau`). Works.
- `gear.luau` with `collect.luau`, and `solo.luau` (one-player games in their panel): **unfinished, both stop with an error.** Finish or delete them.

## Watch out for

- **Frame rate first.** About 1,600 more parts outside than `cloud/hunt-only`, plus about 150 in the hall.
- **Merging** with `cloud/plug-fights`, `cloud/eon-learns`, `cloud/hideouts` and `cloud/eon-moves`: expect to meet in `HuntHud`, `Sidearm`, `SortieSites`, `init.server` and the event list in `tests_pure/support/roblox.luau`. Those branches rename the plugs to Strike, Radar and Comms.
- The big wall (`HuntWall`) keeps its look: he picked it.

## Waiting on his yes

- Upload of the 11 country models (`assets/country/country.glb`, key `RogueCountry`). The versions made of parts show until then.
- Upload of the keyboard, once it is finished.
- Publishing.
