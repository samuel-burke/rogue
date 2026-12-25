# Models: what is made, and what stays blocks

Samuel, Dec 23, 2026: "Can you build all the blender stuff?" This is the list for branch `cloud/models`. The older sets are `assets/props`, `props2` and `props3`.

## Rules for every model

- **Same size and place as the blocks it replaces.** The blocks stay in the code: they are what you bump into, and what you see until the model is uploaded. A model never makes a way narrower.
- **One style.** Gunmetal and olive steel, chamfered edges, bolts, hinges, vents, worn paint colours, small lamps. Serious military hardware. Nothing round and cute, no bright toy colours, no faces, no jokes, no real brands or logos. No written words on a model: signs are drawn by the game.
- **Light for a phone.** One mesh per material, 3 to 6 meshes a model. Budgets are below, and Roblox's own limit is 20,000 triangles a mesh. What is there many times gets the smallest budget.
- **Nothing thin that flickers.** No detail under 0.03 studs, and no two faces of different layers in one plane (the script prints COPLANAR). No FLIPPED and no CAP FOLDS lines either.

## Axes

As in `assets/props3`. In the build script: Y up, X to the viewer's right, the front towards +Z. The file and the game have it turned half round: front at -Z, and what is at +X in the script is at -X in the game.

Layers and what the game does with them: `Body` (gets the ArmorPaint surface if its material is Metal, casts a shadow), `Dark` (casts a shadow), `Metal`, `Accent`, `Rubber`, `Concrete`, `Glass`, and `Glow` (neon, the game may change its colour). Pieces that move are made in `group("Name")` and get their own meshes: `<Prop>_<Name><Layer>`.

## The three sets

Origin is on the floor under the middle unless it says otherwise. Sizes are width (X) x height (Y) x depth (Z), in studs. A character is about 5 studs tall.

### `assets/basement` (key RogueBasement)

| Model | Size | Budget | What |
|---|---|---|---|
| CoolantTank | dia 6 (foot 6.8, 0.6 high), body to y 11.4, neck to 12 | 3200 | Upright pressure tank: skirt foot with bolts, two or three bands, domed top, a neck of radius 0.7 where the game's pipe of 1.3 goes in, a level glass (`Glow`, teal) between guards, a gauge, a drain valve low down, a manhole plate. Detail within radius 3.4 |
| RackBayA, RackBayB, RackBayC | 4.6 x 9 x 2.6 | 1800 each | One bay of steel storage rack, open front and back, bays stand side by side. Shelves at y 0.4, 3.4, 6.4 (tops at 0.5, 3.5, 6.5), posts at both ends half as wide so two bays share one, punched uprights, cross brace. Loaded with a food store: A cartons and tins in trays, B sacks and a water drum, C closed crates and jerry cans, some gaps |
| Freezer | 6 x 9 x 4 | 1800 | Walk-in cold store front: insulated panels, one heavy door with a long lever and hinges, a small thermometer (`Glow`, pale blue), a cooling unit with a fan grille on top within the 9 |
| AirDuct | 6.75 (X) x 1.8 x 2.2, origin in its middle, hangs | 700 | One length of sheet steel duct: flanges at both ends, stiffening creases, a slatted outlet underneath, two hanger rods up to y +1.4 |
| CableBox | 1.4 x 3 x 2.6 | 900 | Floor junction box: hinged cover with latches, three cable glands on the side at script +X, y 2.1 to 2.5, a lamp |
| BayLamp | 9 (X) x 1.6 x 1.4, origin on the ceiling, hangs down | 350 | Industrial strip lamp: folded steel tray y -1.45 to -1.15, two rods to the ceiling, end caps, wire guard, `Glow` tube 8.4 long whose underside is at -1.57 |
| DoorFrame | opening 7 x 9, depth 1.6 | 1100 | Heavy steel frame of a bunker doorway. Nothing further in than x = +-3.2 or below y 8.6. Out to x +-4.0 and up to y 9.35 on the wall faces, 0.3 proud of each. Bolts, gussets at the top corners, worn kick plates, hazard paint low on the jambs |
| PoleBase | dia 5 x 0.5 | 600 | Landing mat round a fire pole: rubber pad in segments, steel rim, a bolted collar of radius 0.5 round the pole (pole radius 0.25) |
| GaleFan | dia 7.8, origin in the middle of the fan on the wall, front away from the wall, depth 1.4, wall | 2800 | Big intake fan: round housing with bolts and gussets, a guard of rings and bars at the front, `Glow` lamp 1.4 x 0.4 at y -4.3. group `Rotor`: five twisted blades of radius 3.3 and a boss, turning about local Z, clear of guard and wall |
| Searchlight | dia 2.7 x 2.6 long, origin in its middle, float | 1800 | EON's search lamp seen from below: drum housing, cooling fins, rim with bolts, `Glow` lens at the front (script z +1.48), a yoke at both sides |
| SearchlightMount | from y 0 (lamp's middle) up to 4.8, float | 500 | Ceiling plate 2.4 square, a tube, a pan motor, the fork that holds the yoke (clear of a head of radius 1.5 that turns every way) |
| Loudspeaker | plate 8 x 5, depth 0.9, origin in the middle of its back, wall | 1500 | A pair of big horn or cone loudspeakers on a steel plate for a bunker hall, grilles, conduit |

### `assets/tower` (key RogueTower)

| Model | Size | Budget | What |
|---|---|---|---|
| TowerMast | 0 to 47 high, legs 4.5 out from the middle at the foot, 1.8 at 47 (straight between) | 9000 | Lattice mast in angle or tube steel. Levels at 0, 12, 23, 33, 41, 47, crossed braces and a ring of girts at each, gusset plates, concrete feet 2.2 square and 1 high, a caged ladder on script -X (game +X, east), two cable runs up the middle |
| TowerDeck | 9 x 9, floor 0 to 0.4, rails to 3.6, then a neck to 14.6 | 3000 | Round the mast's top: grating deck, handrails with two bars and kick plate, a neck 1.7 square to 14.6 with four stays from the deck to y 8, a hatch, equipment boxes and small panel antennas on the rail |
| WarnBeacon | 1.2 x 1.3 x 1.2 | 260 | Aviation warning light: base, ribbed `Glow` dome, wire cage |
| MastLamp | 1.1 x 0.7 x 1.1 | 220 | Small sealed flood lamp shining up, `Glow` on top |
| DishDrive | origin at the hinge; turntable 3 x 0.8 x 3 at y -3.8 to -3, motor 1.8 x 2.4 x 2 at y -3.4 to -1, 2.6 behind (script z -2.6), float | 1200 | What turns the dish: slew ring, two cheek plates up to y 0 at x +-1.1, gearbox and motor |
| ControlBoard | 20 x 10.8 x 3.6 | 3200 | An outdoor control stand. Its face is at z 0 and must stay flat and clear at x -9.6..9.6, y 0.3..8.3 (the game hangs a breaker, two wheels, a key box and signs there: detail there at most 0.05 deep). Panel z -0.4 to 0, four posts behind, a small roof from z -1 to +2.4 at y 10.6, a `Glow` strip 18 long under its front edge at z 1.9, conduits and cable tray behind |
| KeyBox | 2 x 2.2 x 1, origin in the middle of its back, wall | 700 | Steel lock box: a round key lock at y -0.2, script z 0.85. group `Key`: a big key with a grip, turning about local Z at (0, -0.2, 0.85), out to z 1.7. Leave (0, 0.75) free for the game's lamp |
| RadioHut | 9 (X) x 8.6 x 12 (Z), roof to 9.2, cooler to 11, front has the door | 2600 | Concrete equipment hut: plinth, flat steel roof 0.5 over all round, a steel door 3.6 x 7 at script x -1.5, a louvre 2.6 x 2.7 at script x +2.3, y 4.2 to 6.9, a cooler unit on the roof 3 x 1.6 x 3.4 at script z -2, cable entry, gutter, a lamp housing over the door (no Glow, the game has its own at y 8) |
| PersonGate | posts at x +-4, 0.8 square, 10 high, beam to 10.55 | 900 | Security gateway in a fence: posts with base plates, box beam, a card reader post box, camera |
| RoadLamp | 14 high, foot 1.2, head at y 14, 2 x 0.3 x 2.4 reaching from z -0.4 to 2 | 700 | Street lamp: tapered pole, inspection door, short arm, flat head with `Glow` underneath |
| MastCabinet | 2.4 x 4 x 3 | 900 | Outdoor cable cabinet: two doors on script -X, louvres, sloped top, conduits up |
| ControlDoor | 3.5 x 7.8 x 0.24 | 700 | A steel door leaf with a window, a push bar at y 3.55 on the front, hinges at script +X |
| Cupboard | 2.4 x 2.82 x 1.8 | 420 | Low steel cupboard: two doors on the front, a worn top, recessed plinth. They stand side by side |
| FieldRadio | 1.7 x 0.9 x 1, whip aerial to y 3 at script x +0.6 | 1300 | Military field radio: dials, handset on a coiled lead, handles, small `Glow` display |
| RelayHousing | 6.8 x 1.5 x 3.3, whips at x +-2.4 to y 8.6 | 1500 | Roof housing over a rack: louvred steel box, sloped rain edge, two whip aerials with `Glow` tips, cable glands |
| MapRoll | 2.4 (Z) x 0.34 | 300 | Three rolled maps, one half open |
| Mug | dia 0.36 x 0.42 | 200 | Enamel mug |
| FlushLamp | 7 (X) x 0.45 x 1.6, origin on the ceiling, hangs | 260 | Flat sealed ceiling lamp, `Glow` underneath |
| Sawhorse | plank 9 x 1.6 x 0.6 about the origin, legs down to y -2.25, float | 700 | Road barricade: two A legs, two boards with slanted stripes (`Accent` rust red), sandbag on a foot |
| LeverBox | cabinet 1.5 x 2 x 0.8 about the origin, post down to y -3.75, float | 900 | Pole breaker box: hinged case, conduit. group `Lever`: a red handle 1 long from (0, 0, 0.5), standing up, turning about local X |

### `assets/gear` (key RogueGear)

| Model | Size | Budget | What |
|---|---|---|---|
| BomberDrone | 3.05 x 1.6 x 3.0, body centre at y 0.82, shown 1.7 times as large | 5200 | EON's bomber: heavy armoured quadcopter, thick arms, shrouded rotors, angular hull, a red bomb slung under it (own layer `Bomb`, 1.55 long, 0.6 thick, nose to the front), one hard sensor slit (`Glow`, red). Own meshes `Blades` (still blades) and `Rotor` (thin blur discs), as the old Drone in assets/props has them: read how |
| SpyDrone | 2.7 x 1.3 x 2.7, body centre at y 0.82 | 4600 | EON's spy: slim, long thin arms, no armour, a big stabilised camera ball under the nose with a ringed lens (`Glow`), two whip antennas. `Blades` and `Rotor` too. Easy to tell from the bomber by its outline |
| Sidearm | pointing to the front, origin in the middle of the grip; grip 0.2 x 0.62 x 0.34; muzzle at y 0.47, z 1.14 from the grip | 1800 | Modern full-size service pistol of no real make: slide with cuts, frame with rail and small light, trigger and guard, magazine foot, sights with a small `Glow` dot. group `Slide` for the slide, so it can move back |
| Crowbar | 3.5 long along X, lies on y 0, hook at script -X | 500 | Hexagonal bar, forked claw, worn paint |
| Screwdriver | 1.8 along X, tip at script -X, lies | 420 | Fluted handle |
| KeyCard | 0.9 x 0.05 x 0.6, lies | 160 | Access card: strip, chip, photo field, clip hole |
| RepairKit | 1.56 x 1.05 x 0.9 | 900 | Tool case: ribs, latches, handle, a plain green cross plate (`Glow`, 96 214 130) on the front as now |
| TrapDrive | 1 along X x 0.2 x 0.36, plug at script -X, lies | 420 | Rugged data drive: metal plug, rubber jacket, label field |
| Cutters | 1.3 long, jaws to the front, origin in the fist: grips from z -0.5 to 0.3, jaws to 0.8 | 600 | Insulated wire cutters |
| PowerPlug | 2.7 along X, prongs to script -X, origin in the middle of its 1.9 long head of 0.95, float | 900 | Heavy industrial power plug: collar 1.25, three copper prongs to x -1.85, strain relief at the other end, orange band |
| ExtinguisherNozzle | 0.24 x 0.24 x 0.75, opening to the front, float | 260 | Horn and valve |
| LoreTablet | 1 x 0.1 x 0.72, lies | 260 | Rugged tablet, `Glow` screen on top |
| LoreRecorder | 0.46 x 0.22 x 0.8, lies | 320 | Voice recorder, small `Glow` lamp |
| CardReader | 1.1 x 1.4 x 0.27, origin in its middle, float | 420 | Door card reader: a frame round a flat face at script z 0.12 that must stay free (0.96 x 1.2, the game writes there), swipe slot at the side, tamper screws |
| FuseBox | 1.2 x 1.6 x 0.5, origin in its middle, float | 600 | Open fuse box: shell, door folded back at the side, two clips that hold a fuse of 0.34 x 0.8 x 0.2 at script z 0.33 |
| Fuse | 0.34 x 0.8 x 0.2, origin in its middle, float | 180 | Cartridge fuse |

### `assets/country` (key RogueCountry)

For the country around the base (docs/MAP.md). The game gives `Body` its colour, and has them many times, so they are light.

| Model | Size | Budget | What |
|---|---|---|---|
| PineTree, PineB | 26 high, 12 and 10 wide | 1400, 1000 | A ragged spruce and a thinner pine with a bare trunk. Stretched from 17 to 34 high |
| DeadTree | 26 high, 9 wide | 550 | No bark, top broken off |
| ParkedSedan, ParkedPickup, ParkedVan | 6.5 x 4.9 to 6.7 x 13.2 | 2000 to 2400 | No make, flat tyres, dead lamps |
| HouseWindow | glass 3.2 x 4 from y 0, wall | 180 | Sash window, hundreds of them |
| ShopWindow | 5.6 x 7.2, wall | 400 | One bay of a shop front, bays stand side by side |
| HouseDoor | 4.4 x 8.2, wall | 500 | Door in its frame with a light over it |
| RoofUnit | 5 x 3.4 x 4 | 950 | Air conditioner |
| Boulder | 6 x 4 x 5 | 400 | Broken rock |

### `assets/industry` (key RogueIndustry) and `assets/town` (key RogueTown)
Baked, see `docs/BLENDER_MODELS.md`. What each is for is `place` in their parts.json, the way they are used is in `docs/MAP.md`.

## What stays blocks, on purpose

- Walls, floors, lids, stairs, landings, openings and the control room's glass: they are cut to `Base.luau`.
- Beams, conduits, high ducts and cable runs near a ceiling: straight steel that nobody gets close to.
- Roads, lines, signs with words, the yard's ground, hills, the town's towers.
- Rails on the stairs and round the pole: round bars already, and they must end exactly where the walk stops.
- Screens and lamps that the game draws on.
- The car's and the truck's doors, `Models/Staff` and the truck bench: those are the Mac's.
