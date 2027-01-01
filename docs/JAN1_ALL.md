# Everything from January 1 in one: new guns, 18 epic skins, real sounds

For the Mac. Branch `cloud/jan1-all`. This one guide is enough. The three it is made from stay beside it for the details: `LEGENDARY_GUNS.md`, `EPIC_SKINS.md`, `REAL_SOUNDS_GUIDE.md`. **Where they say something else, this one counts.** Nobody has seen or heard any of it in Roblox.

Samuel, Jan 1: "Publish everything". That is a private publish to him and his testers, and the uploads it needs. Not for the public. The surprise attack "It hears you" is not in here and stays out.

## What is in it
| | |
|---|---|
| **Three legendary guns** | VESPER (pistol), HALBERD (rifle), BREAKWATER (shotgun), each with a model and sounds of its own and the 5% |
| **New sounds for the plain guns** | pistol, rifle and shotgun |
| **18 epic skins** | 12 for the plain guns, 6 for one vehicle each, by name in `EPIC_SKINS.md` |
| **Real sounds everywhere** | every generated effect is out, licensed backup music, real footsteps |
| **The rarities** | LAST WORD, NIGHTJAR and THUNDERHEAD are epic now and lose the 5%. Who has one keeps it. Samuel was told |

214 skins: 81 standard, 106 rare, 24 epic, 3 legendary. The odds are his: 60, 27, 10, 3. Worked out: the first epic after about 10 wins, all 24 after about 240, the first legendary after about 34.

## 1. Put it on your newest code
Start from `mac/v90-inspect`, or whatever is newest. **Don't merge the branch**: it has the old garage with six bays and the cloud's old copies of things you have changed since. Take only what is new since `15f3f46`, which is the last state from before today's work:

```
git fetch origin cloud/jan1-all
git checkout -b mac/jan1-all
B=15f3f468393ae1d8160208aaf8f749c5f62e252c; N=origin/cloud/jan1-all
git diff -z --name-only --diff-filter=A $B $N | xargs -0 git checkout $N --
git diff --diff-filter=MD $B $N -- src tests_pure tools docs assets/ten-vehicles > /tmp/jan1.patch
git apply --3way /tmp/jan1.patch
```

The `git checkout` of files brings about 180 new ones. **Look first whether you have one of the same name**, because it writes over it. The patch changes the old files and takes one away (`client/PackRegions.luau`). On the cloud's own code it goes on clean. On yours it will not everywhere.

**By hand, and who wins:**

| File | What to do |
|---|---|
| `client/GunView.luau`, `shared/GunPose.luau` | **Yours win for the inspect animation, the triggers and the camera fix.** Add the new guns to them: the numbers from `LegendaryGuns.gun`, each piece from `LegendaryGuns.pose`, the hand from `LegendaryGuns.support`. Order in `GunView.step`: `GunPose.view(kind, sight, state, look and look.hip)`, then your inspect on top, then the pieces and arms. During the inspect the left hand of a new gun goes to `LegendaryGuns.support(look, ...)` |
| `client/Rewards.luau`, `client/ItemsHud.luau` | your menu, case opening and pickers win. Keep from here: `LegendaryShots.add` and `.start`, every gun sound asking `LegendaryShots.play` first, the words "EPIC PACKER PAINT" in `Rewards.news`, and the slot's picture of the gun they have on |
| `shared/Skins.luau` | both sides. `EpicSkins.add(DESIGNS)` stays before `MoreSkins.add(DESIGNS)` |
| `client/Paint.luau` | the one line with `EpicSkins.sheet`. Wherever your case opening or a picker paints by itself, it needs the same line |
| `server/Items.luau` | `ownModel`, `build(item, player)`, `watchSkins`, and the three names in `Props.share` |
| `client/Sidearm.luau`, `client/GunFx.luau` | the same numbers for other people's guns, `GunSound.isLast`, the flash |
| The sound files (`Foley`, `SoundSwap`, `Sounds`, `Soundtrack`, `WorldSounds`, `TruckControls` and so on) | from here, unless you changed that very line. If a volume of yours was set by measuring and the recording is the same, yours wins |
| `assets/ten-vehicles/VehicleSounds.luau` | your copy of it is somewhere in `src`. Carry the changes over |
| The case opening, the pickers, the ADMIN panel (only on your side) | a picture or the model for all 21 new ones. `ReplicatedStorage.HandModels` has `VesperProp`, `HalberdProp`, `BreakwaterProp`. `assets/paints_epic/icons` has a clear picture of each skin, 1024 x 512 |

**These sounds have to stay as they are** (Samuel asked): `Hit`, `Weak` (the crit) and `Down` in `GunSound.luau`, and `GuardMiss`, `NearMiss`, `BulletStone`, `BulletMetal` and the other metal hits in `Foley.luau`. Nothing here touches them. If you have newer ones for hits, crits, armor or a bullet past the ear, keep yours.

Then search all of `src` for the old generated or studio sounds, also in code the cloud never saw. The list with what to put in their place is step 2 of `REAL_SOUNDS_GUIDE.md`.

## 2. Upload
| What | How many | Then |
|---|---|---|
| The GLB in `assets/vesper/`, `assets/halberd/`, `assets/breakwater/` | 3 models | look at each in Studio first. Ids to `assets/roblox_ids.json`, then `python3 tools/make_models.py` |
| `assets/paints_epic/*.png`, not the folder `icons` | 122 images | `assets/paints_epic/ids.json`, then `make_paints.py model`, `make_more_paints.py model`, `make_epic_paints.py model`, in that order |
| `audio/legend_vesper.wav`, `legend_halberd.wav`, `legend_breakwater.wav`, `gun_sidearm.wav`, `gun_rifle.wav`, `gun_shotgun.wav` | 6 sounds | the six numbers in `LegendaryShots.FILES`. Let the game use them |
| `audio/real/footsteps/step_1.wav` to `step_8.wav` | 8 sounds | the eight numbers in `SHOES`, at the top of `client/WorldSounds.luau` |

- The pictures of the sidearm and the shotgun and the color of the whole vehicles are 4096. See that they arrive at that size. At 1024 the pistol and the shotgun would be soft.
- **Don't publish with one missing.** `Skins.MODELS_IN` and `EpicSkins.IN` already have everything on, so a case can give it. What could not be uploaded: set that gun to `false`, or take that number out. Never all three guns, or the legendary tier is empty.
- If a sound is refused: a gun falls back to recordings the game has, and the footsteps to the library's stomp. Nothing breaks. Tell Samuel.

## 3. Measure
Measure these 36 in Studio, as on Dec 25, and add them to `shared/SoundLevels.luau`. Don't make numbers up. Then set the volumes by them.

```
9112775414, 9112780462, 9112812185, 9112812233, 9112838465, 9112838668,
9112838931, 9112838943, 9112839293, 9112839511, 9112839635, 9112839813,
9112840423, 9112889325, 9112971190, 9112972352, 9113169252, 9113169429,
9113169432, 9113417360, 9113524237, 9114239378, 9114265349, 9114523161,
9114523358, 9114523629, 9114523636, 9116930239, 9116930515, 9117872810,
9119077201, 9119077202, 9119077419, 9119108239, 9119108923, 9120549625
```

REENTRY's flame is one of them (9112839635). Measure the eight footsteps too, once they are up. What is a guess about where a sound starts and stops is in step 5 of `REAL_SOUNDS_GUIDE.md`. The loudness of the six gun files is `LEVEL` in `client/LegendaryShots.luau`.

His rules for sound: nothing too loud or too quiet, not cluttered, no pounding drums, no beeps that nag, each vehicle its own.

## 4. The credit lines
Two of the recordings may only be used with their makers named. This goes in **the game's description on Roblox**, before or with the publish, word for word:

```
Restrained Firearms Soundpack
https://envalid.com
Sound effects by DailySounds (https://dailysounds.org), CC-BY 4.0
The recordings were edited.
```

If Roblox does not take the addresses in a description, put the whole of it on a small credits page in the game's menu, and the names without the addresses in the description. Tell Samuel which it was. All other sources need no credit (`SOUND_CREDITS.md`, `REAL_SOUNDS_CREDITS.md`).

## 5. Look and listen in Studio
1. **Each new gun in first person:** in the hands, aiming, a shot, loading it half full and empty, **your inspect animation**. Halberd and Breakwater reach 1.3 studs behind the grip: does the back end go through the camera? Then on somebody else: on the back, in the hand, firing. Change the skin with the gun in the hand, and drop it.
2. **The 12 gun skins on your guns with the new triggers.** They were drawn on the old ones. Look for stretched or foreign color at the trigger. Then SUNKEN and PAYLOAD (a lot of metal) in the bunker and in daylight.
3. **The 6 vehicles** whole, dented, smashed and mended, doors open, turret turning. Writing the right way round on both sides.
4. **A case** of each: a new gun, an epic gun skin, an epic vehicle skin. The words, the picture, PUT IT ON. An old save with NIGHTJAR: still there, now epic.
5. **All six guns by ear,** next to each other: a magazine held down, under a roof and outside, the last round, loading, another player's from 50 and 150 studs. Over them a hit on armor, a crit and a bullet past the ear: all three still clear?
6. **One whole round** for the other sounds: vehicles (a click where a loop starts again?), the helicopter, drones, steps on concrete, the horn, the music.
7. **A phone** with four players in different skins: frame rate and memory. If it is heavy, make the color of the vehicles 2048 first.

## 6. The tests
In the cloud, each of the 124 files by itself, in a small stand-in for Lune: **1,476 pass, 17 fail.**

| Fail | Why |
|---|---|
| 4: two in `sound_levels`, one in `more_skins`, one in `rewards_screen` | the new recordings are not measured yet. Tried with pretend numbers: all three files pass. So they pass after step 3, if the volumes fit |
| 13: seven in `hunt_hud`, two in `silo_field`, one each in `game`, `hideouts`, `map`, `pointer` | the stand-in, or older. The same 13 failed before any of today |

Any other failure is from putting it together with your code.

`lune run tests_pure/run` on the Mac is the real check.

Not checked in the cloud: Studio, a real server, Rojo, the type checker, and all of this together with your code since version 82.
