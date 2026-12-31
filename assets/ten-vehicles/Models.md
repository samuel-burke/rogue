# The models

One folder for each vehicle: `Name.glb` with `Name_parts.json`, and the same for `NameDented` and `NameSmashed`.

- **Ready to upload as they are.** `tools/one_mesh.py` has been run on them: every mesh is one piece, named as in the parts file. Check: names, sizes, triangles (under 20,000 each) and door hinges all match.
- **The paint is inside the GLB,** at 2048. Before an upload, bring the inside pictures (`...In_...`) and all but the outside color down to 1024. See "What to upload to Roblox" in the driving guide.
- **parts.json** has the same shape as `assets/patrol2/parts.json`: `props`, each with `meshes` and, for what moves, a `hinge` with `pivot`, `axis` and `degrees`. In `tools/make_models.py` only `RoguePatrol` gets its hinges written today, so let the new sets through there too.
- `wheels` lists where the one wheel goes. `gun` (Bulwark, Goliath, Ridgeback) has the two pivots and the limits.
- The dented and smashed files hold only what changes. Wheels, cabin and steering wheel come from the clean one.
- Upload `NameDented` and `NameSmashed` last. The vehicles work without them.

In this folder so far: Bandit, Outrider, Drover, Unit 07, Bulwark, Ridgeback. The Anvil, Longhaul, Packer and Goliath follow.
