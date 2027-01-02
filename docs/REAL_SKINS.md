# Twelve epic gun skins, finished like real guns

Drawn and written in the cloud on Jan 2, 2027, for the Mac. Branch `cloud/real-finish`, made from `cloud/jan1-all`, so it does **not** have what came after that on the Mac (versions 92 to 98). Samuel picked all twelve from pictures: "All nine plus my three." **Nobody has seen any of it in Roblox.** The numbers are those on his pictures.

| No. | Id | Name | For | | No. | Id | Name | For |
|---|---|---|---|---|---|---|---|---|
| 43 | `Retention` | RETENTION | Sidearm | | 49 | `Oxblood` | OXBLOOD | Rifle |
| 44 | `Billet` | BILLET | Sidearm | | 39 | `Armature` | ARMATURE | Rifle |
| 45 | `SlowBurn` | SLOW BURN | Sidearm | | 50 | `LadderNine` | LADDER 9 | Shotgun |
| 46 | `FieldIssue` | FIELD ISSUE | Sidearm | | 51 | `Deckhand` | DECKHAND | Shotgun |
| 47 | `Treeline` | TREELINE | Rifle | | 41 | `FirstWall` | FIRST WALL | Shotgun |
| 48 | `LayoutBlue` | LAYOUT BLUE | Rifle | | 42 | `Breakthrough` | BREAKTHROUGH | Shotgun |

Each is epic and for that one gun only. No boost and no sound of their own.

## What is different this time: the gun gets another mesh
The plain pistol and shotgun share one picture with the drones and more, and have about a tenth of it. That is why skins on them are soft from up close. These twelve have a whole picture for one gun, so the gun has to be laid out on it in another way. `assets/fineguns/fineguns.glb` has the same three guns with that new layout: `FineSidearm` (Body, Slide), `FineRifle` (Body, Bolt), `FineShotgun` (Body, Pump). Same shape, size and place, piece by piece. About three times sharper on the pistol and the shotgun, 1.6 times on the rifle.

`client/Paint.luau` puts picture and mesh on together with `MeshPart:ApplyMesh`, and takes both off together. **These pictures on the old mesh are a scrambled gun, and so is an older picture on the new mesh.** So if the picture or the mesh is not there, or ApplyMesh fails, the gun is plain paint in the skin's main color. The plain guns and all older skins keep their meshes.

**The triggers.** These meshes were made from the cloud's guns, which still had the triggers that bend the wrong way. They are turned the right way here, the hollow side to the front, in all three. Hold one next to yours: if you changed anything else on the three guns, a gun will lose that change while it wears one of these twelve. Then make the change in `fineguns.glb` too, without touching its UVs.

## The one switch
`RealSkins.IN` in `src/shared/RealSkins.luau`. Take a number out and that skin is in no case. Who has won it keeps it in the save and sees the plain one. **A case can give one as soon as the code is in, uploaded or not.** So leave a number in only when its four pictures and its gun's mesh are up.

## The files
New, take them as they are: `src/shared/RealSkins.luau`, `tests_pure/real_skins.spec.luau`, `tools/make_real_paints.py`, `assets/fineguns/`, `assets/paints_real/`, this page.

Changed, all small (`git diff origin/cloud/jan1-all cloud/real-finish -- src tools tests_pure`):

1. **`src/shared/Skins.luau`**: the `require` at the top, and `RealSkins.add(DESIGNS)` between `EpicSkins.add(DESIGNS)` and `MoreSkins.add(DESIGNS)`.
2. **`src/client/Paint.luau`**: `Was.mesh`, `shape`, three lines in `strip`, two in `keep`, and the part in `cover` that starts with `RealSkins.isOurs`.
3. **`src/server/Items.luau`**: `"FineSidearm", "FineRifle", "FineShotgun"` in `Props.share`, so the players' side has the meshes in `ReplicatedStorage.HandModels`.
4. **`tools/make_models.py`**: the set `"RogueFineGuns": "fineguns"`.
5. **`tests_pure/`**: `RealSkins` in the pretend `Parent` of `legendary_guns.spec.luau` and `rewards_rules.spec.luau`, `world.methods` in `support/roblox.luau`, and in `rewards_screen.spec.luau` the most skins one line of the old skins page may hold: 24 in place of 20, because each gun has four more. Who has every one clicks through 24 there, so the Mac's page with pictures is the better place for it.

**Only on the Mac:** the case opening, the pickers at the armory and the garage, the ADMIN panel. Each has to go through `Paint.put`. One that clones a surface out of `Paints` by itself would show a scrambled gun with these twelve. `Paint.put` works on any model with `AirSidearmProp`, `AirRifleProp` or `AirShotgunProp` in it, or that is one. `assets/paints_real/icons/<Id>.png` has a picture of each, 1024 x 512 with a clear background, with the right triggers.

## To upload, after Samuel's yes
1. **The meshes:** `assets/fineguns/fineguns.glb`, one model with six meshes and no pictures. The ids under the key `RogueFineGuns` with `tools/add_ids.py RogueFineGuns assets/fineguns/parts.json`, then `python3 tools/make_models.py`. Until all meshes of a gun are there, that gun's four skins are plain paint.
2. **48 images:** `assets/paints_real/*.png`, not the folder `icons`. Color and normal are 4096, roughness and metalness 2048 (`python3 tools/make_real_paints.py list`). **Look at the size that arrives.** At 1024 most of what makes these look real is gone: the small markings, the screws, the thin worn edges.
3. Write `assets/paints_real/ids.json`: `{"Billet": "rbxassetid://...", "Billet_Normal": "..."}`, by file name without `.png`.
4. `python3 tools/make_real_paints.py model`, **after** the other three `make_*paints.py model`. A skin goes in only with all four pictures. It says what was left out and which mesh is missing.

## To look at in Studio
1. **One of each gun first:** BILLET, OXBLOOD and LADDER 9 in the hand, before the eyes, on the back, on somebody else. Scrambled color means picture and mesh are not together.
2. **Change skins with the gun in the hand:** plain, BILLET, GEODE, BILLET, VESPER, BILLET, plain. Look at the slide each time, and at the view before the eyes too: it is a copy of the gun, made when the gun is drawn.
3. The slide, the bolt and the pump moving, and loading. They must not jump: size and place are kept from before.
4. Seams: thin lines where two parts of the layout meet, from up close and from 30 studs.
5. The dark ones in a dark corridor (RETENTION, ARMATURE). Roblox's metal mirrors only the sky and the lamps. If one is too black, lift its color a little (`SurfaceAppearance.Color` cannot go over white, so in the picture).
6. Four players with four of them, on a phone: frame rate and memory. 4096 is four times the memory of 2048. If it is heavy, make the normal maps 2048 first, then the color of the rifles.
7. A case that gives one, PUT IT ON, leave and come back.

## The numbers
226 skins on this branch: 81 standard, 106 rare, 36 epic, 3 legendary. The odds have not moved (60, 27, 10, 3). One win in ten is an epic, and none comes twice, so all 36 take about 360 wins (24 took about 240).

## Tests
Each of the 125 test files by itself, in the cloud's stand-in for Lune: **1,486 pass, 17 fail.** The same 17 fail on `cloud/jan1-all` without this: 13 older ones, and 4 that wait for the new recordings to be measured, which the Mac has done since. `real_skins.spec.luau` has 10 new ones: the twelve are whole, each picture has its size, the meshes have the plain guns' size and place, and picture and mesh always go on and come off together, from skin to skin, and with something missing.

Not checked: Studio, a real server, what Roblox makes of 4096 pictures, `ApplyMesh` in the real game, and this together with the Mac's newest code.

## Put it on your newest code
**Don't merge the branch**: under it is the cloud's old copy of everything from before version 91. Take only what is new:

```
git fetch origin cloud/jan1-all cloud/real-finish
B=origin/cloud/jan1-all; N=origin/cloud/real-finish
git diff -z --name-only --diff-filter=A $B $N | xargs -0 git checkout $N --
git diff --diff-filter=M $B $N -- src tests_pure tools > /tmp/real.patch
git apply --3way /tmp/real.patch
```

Where your `Paint.luau` has changed since, keep yours and put the pieces of step 2 above in by hand.
