# The legendary guns with a model of their own

> Jan 1, later: all of today is together on `cloud/jan1-all`. Go by `docs/JAN1_ALL.md`. This one is for the details.
Samuel, Jan 1: "Legendary needs a new blender model. So like a different pistol model. New rifle model…" He saw realistic designs for all three and said "Finish all three". Then: "Make sure each legendary gun has legendary sound effects.", and "No generated sounds in the game. All real sound effects." He picked by ear from two sets of clips: "As are for the org guns. B for the new guns." So this branch has new sounds for the plain pistol, rifle and shotgun too. Made in the cloud. **Nobody has seen or heard any of it in Roblox.**

| | Gun | What is different about it | Triangles | Moving pieces |
|---|---|---|---|---|
| **VESPER** | pistol | the front half is a silencer and never moves; only a short bolt behind it does | 3,400 | Bolt (with Counter and BoltGlow) .235, Magazine |
| **HALBERD** | rifle | the magazine is behind the grip; the whole barrel slides into the body with each shot | 10,773 | Barrel .085, Carrier .19, Magazine |
| **BREAKWATER** | shotgun | the barrel is under the tube and ends in teeth; six shells in a rack on its left | 9,191 | Pump .24, Bolt .26 |

They are legendary, so each has the 5% and nothing more. They fire, load and spread like the plain gun of their kind.

## Files
New, take them as they are:
- `assets/vesper`, `assets/halberd`, `assets/breakwater`: a GLB each, one atlas of 2048 (Color, Normal, Roughness, Metalness) inside it, and `parts.json`
- `src/shared/LegendaryGuns.luau`: where each barrel ends, its sights, the port, the left hand, which pieces move and how far, the magazine, the place for the number of rounds
- `audio/legend_vesper.wav`, `audio/legend_halberd.wav`, `audio/legend_breakwater.wav`, and `audio/gun_sidearm.wav`, `audio/gun_rifle.wav`, `audio/gun_shotgun.wav` for the plain guns: all that each gun sounds like, in one file each
- `src/shared/LegendaryCuts.luau`: where each piece is in those files. Written by the tool below, never by hand
- `src/client/LegendaryShots.luau`: plays them
- `tools/cut_guns.py`, `tools/cut_guns_demo.py`: cut the files from the recordings (`python3 tools/cut_guns.py RECORDINGS audio demo`, with numpy and ffmpeg). `demo/` gets one file a gun to listen to, with the game's own timing
- `docs/SOUND_CREDITS.md`: every recording, who made it and on what terms
- `tests_pure/legendary_guns.spec.luau`

The hooks (`git diff origin/cloud/skins-and-case-rules -- src tools`, then `git apply --3way`), by hand if that fails:
1. **`server/Items.luau`**: `ownModel`, and `build(item, player)` which uses it, writes the attribute `Look` on the model and puts `Counter` in its own place. `wear` passes the player; `lay` does not, so a gun on the floor is a plain one. `Props.share` has the three names. `watchSkins` makes the gun again when the skin is another model.
2. **`shared/GunPose.luau`**: `view` takes a hip place as a fourth argument.
3. **`client/GunView.luau`**: the numbers from `LegendaryGuns.gun`, each piece from `LegendaryGuns.pose`, the hand from `LegendaryGuns.support`.
4. **`client/GunFx.luau`**: `slide` takes a pose, `flash` takes a share (Vesper's silencer keeps most of it in).
5. **`client/Sidearm.luau`**: the same numbers for a body others see, the flash and the case; the number of rounds is as wide as its plate.
6. **`client/ItemsHud.luau`**: the picture on the slot is that of the gun they have on.
7. **`client/Rewards.luau`**: `LegendaryShots.add` and `.start`, and every sound of the gun in the hand asks `LegendaryShots.play` first. **`client/GunSound.luau`**: `isLast`, which Sidearm sets before a shot that empties it. In Sidearm, other people's shots ask `LegendaryShots.at` before Foley. `Soft`, which was three silenced shots uploaded by players with no clear licence, is now the Beretta recording, quiet.
8. **`shared/Skins.luau`**: the three designs behind `Skins.MODELS_IN`.
9. **`tools/make_models.py`**: `RogueVesper`, `RogueHalberd`, `RogueBreakwater`.

## By hand, next to what the Mac has (version 89 and mac/v90-inspect)
This branch was made from cloud/skins-and-case-rules and has never seen that code.
- **The inspect animation** (V, `GunPose.inspect`) is not on this branch. Keep the Mac's. In `GunView.step`: first `GunPose.view(kind, gun.sight, state, look and look.hip)`, then the inspect on top of it, then the pieces and the arms from that grip. Both arms hang on the grip, so they follow. While it plays, the left hand of a gun with a `look` belongs at `LegendaryGuns.support(look, ...)` and not at the plain gun's support: Breakwater is held by its pump, Halberd by its long handguard. Halberd and Breakwater reach 1.3 studs behind the grip, more than the plain ones: see that the back end does not go through the camera when the gun tips, and if it does, move the gun out a little for these two.
- **The triggers** that the Mac turned round are the plain guns' meshes. Nothing here touches those. The three new ones curve forward, toward the muzzle (checked in the GLB files).
- **Files that other branches change too:** `client/Rewards.luau`, `shared/Skins.luau`, `client/ItemsHud.luau`, `server/Items.luau`, `docs/CASE_RULES.md` and `tools/make_models.py` with the skins (the 18 new epics and mac/v89-skins). cloud/real-sounds has no file in common with this branch: it leaves the guns alone.

## Putting them in
1. Look at each GLB in Studio first. Then upload, after Samuel's yes (`docs/BLENDER_MODELS.md`), and write the ids to `assets/roblox_ids.json` under the three keys. `python3 tools/make_models.py`.
2. Upload the six files, `audio/legend_*.wav` and `audio/gun_*.wav`, as audio, also after his yes, and give the game permission to use them. Write the six numbers in `LegendaryShots.FILES`. At 0 a plain gun sounds as it did before and a legendary one plays a stand-in made of recordings that the game has (`SHOTS`), so nothing breaks without them.
3. `Skins.MODELS_IN`: set each to true **only when its model is up**. Before that it can't come out of a case, and whoever has it by the ADMIN panel sees the plain gun.
4. Then `Skins.TO_EPIC` to true for Last Word, Nightjar and Thunderhead. Samuel knows: who has one keeps its look and sound and loses the 5%. `rewards_rules.spec.luau` asks for `false` there, so change that test with it.
5. The case opening and the skin pickers at the armory and the garage are only on the Mac: they need a picture or the model for each of the three. `ReplicatedStorage.HandModels` has `VesperProp`, `HalberdProp` and `BreakwaterProp`.
6. Publishing: see `docs/JAN1_ALL.md`.

## To look at in Studio
1. In first person, each gun: how it sits in the hands, aiming (the front sight or the dot in the middle), a shot, a full magazine, an empty one. Nothing of Halberd's back half should be in the camera.
2. Vesper and Halberd: the left hand takes the magazine out, and the new one is in when the click is heard.
3. Breakwater: each shell goes from the rack to the port.
4. The dark metal in the bunker, in daylight and at night. If one is too black, lift `SurfaceAppearance.Color` or the Color map before anything else.
5. On somebody else's body: holstered, on the back, in the hand, firing.
6. Changing the skin with the gun in the hand, and dropping it.
7. The sounds, by ear, the three legendary guns next to the three plain ones: how loud (`LEVEL` in `client/LegendaryShots.luau`), held down for a whole magazine, under a roof and outside, the last round, an empty one, loading, and another player's from 50 and 150 studs. Do the bolt and the pump go with what is seen?
8. A phone: the frame rate with four Halberds in sight.

## The sounds
Every sound is cut from a real recording (`docs/SOUND_CREDITS.md`). Only ordinary editing: cut, layered, equalized, limited, a few percent slower, and for indoors the recording's own echo from the walls of a room.

| Gun | File | The shot | By hand |
|---|---|---|---|
| **VESPER** | `legend_vesper` | Walther PPQ, 9 mm | a pistol's magazine and slide |
| **HALBERD** | `legend_halberd` | Mosin Nagant over a Tikka T3 in .30-06 | a rifle being cocked, a Tikka T3's magazine and bolt |
| **BREAKWATER** | `legend_breakwater` | Winchester Model 12, 12 gauge | a shotgun racked fast, shells |
| Plain pistol | `gun_sidearm` | Ruger Mark III, .22 | as Vesper |
| Plain rifle | `gun_rifle` | AK-47 over a Springfield 1917 in .30-06 | as Halberd |
| Plain shotgun | `gun_shotgun` | Benelli Nova, 12 gauge | a shotgun pumped in two clean parts, shells |

**What this takes over, so that no other branch has to:** in `GunSound.luau` the names Sidearm, Rifle, Shotgun, Soft, MagOut, MagIn, Rack, Pump, Shell and Click, and in `Foley.luau` the names SidearmFar, RifleFar and ShotgunFar, but only for shots of people with a gun. Their entries stay: they are heard until the files are up, by the kite (Sidearm) and by the turrets (ShotgunFar). A paint with a shot of its own (Last Word, Nightjar, Zero Day and the like) keeps that shot and gets the new magazine, bolt and pump.

- **Vesper and the plain pistol are not suppressed recordings.** None with a clear licence was found. They are open pistol shots with the high end turned down.
- The low end of both shotguns is helped by the .30-06 rifle, equalized.
- **Not touched, and to stay (Samuel asked):** what answers a hit and what flies past. `GunSound.luau`: Hit, Weak (the crit) and Down. `Foley.luau`: GuardMiss, NearMiss, BulletStone, BulletMetal and the other metal impacts. `LegendaryShots.play` gives back false for every name but the ten above, so hit sounds that only the Mac has go through as well, as long as they have names of their own. They play over the new shots, on players of their own. Check in Studio with all six guns: a hit on armor, a crit, and a bullet past the ear.
- Four shots each (three for the shotguns), never the same one twice running; the last round has the gun staying open in it.
- What the room or the open gives back is a piece of its own. Outdoors it is the field the guns were recorded in. Indoors is a roof within 40 studs over the camera, and not in a car. It starts at most every 0.28 s and the one before fades, so a held trigger is four voices and two echoes.
- Shots go to the Effect bus and hands to Small, as before. By their peaks the shots are 0 to 3 dB over the recordings they replace.
- **Two of the libraries must be credited**, in the game's description or on a credits screen: the lines are in `docs/SOUND_CREDITS.md`.

## How they were made
Full models of 55,000 to 77,000 triangles in Blender, made to real sizes. The light ones are the same shapes with fewer sides and without the small edges, screws and letters, which are baked onto them. What can't be seen from anywhere, with the pieces at rest or back, is taken out.
