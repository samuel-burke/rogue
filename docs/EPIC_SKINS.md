# Eighteen more epic skins

> Jan 1, later: all of today is together on `cloud/jan1-all`. Go by `docs/JAN1_ALL.md`. This one is for the details.

Drawn and written in the cloud on Jan 1, 2027, for the Mac. Branch `cloud/more-epics`, made from `cloud/skins-and-case-rules`. So it does **not** have what came after that on the Mac (the case opening, the skin pickers, the bent triggers). Merge it into the newer code, and keep the Mac's side wherever the two differ. Samuel picked these from pictures: "All of the new skins." **Nobody has seen any of it in Roblox.** The numbers are those on his pictures and go on from the last batch.

| No. | Id | Name | For | | No. | Id | Name | For |
|---|---|---|---|---|---|---|---|---|
| 16 | `Marquee` | MARQUEE | Sidearm | | 25 | `Embers` | EMBERS | Shotgun |
| 17 | `DryCreek` | DRY CREEK | Sidearm | | 26 | `Lamellar` | LAMELLAR | Shotgun |
| 18 | `NightTide` | NIGHT TIDE | Sidearm | | 27 | `Payload` | PAYLOAD | Shotgun |
| 19 | `Geode` | GEODE | Sidearm | | 28 | `Hedgerow` | HEDGEROW | Bulwark |
| 20 | `Lure` | LURE | Rifle | | 29 | `Whitewash` | WHITEWASH | Goliath |
| 21 | `Handbill` | HANDBILL | Rifle | | 30 | `Tusk` | TUSK | Packer |
| 22 | `Strata` | STRATA | Rifle | | 31 | `Razzle` | RAZZLE | Longhaul |
| 23 | `ThinIce` | THIN ICE | Rifle | | 32 | `Sol` | SOL 900 | Unit07 |
| 24 | `Sunken` | SUNKEN | Shotgun | | 33 | `NearMiss` | NEAR MISS | Anvil |

Each is epic and for that one thing only. No boost. **No sound of their own**: they fire with the gun's plain sound (Samuel, Jan 1: "No generated sounds in the game").

## The one switch
`EpicSkins.IN` in `src/shared/EpicSkins.luau`. Take a number out and that skin is in no case. Who has won it keeps it in the save and sees the plain one.

**A case can give one as soon as the code is in, uploaded or not.** So put a number in `IN` only when its pictures are in `Paints.model.json`. Without its picture a gun or vehicle is only painted in one color.

## The files
New, take them as they are: `src/shared/EpicSkins.luau`, `tests_pure/epic_skins.spec.luau`, `tools/make_epic_paints.py`, `assets/paints_epic/`.

Changed, all small. By hand if the merge does not do it:

1. **`src/shared/Skins.luau`**: `local EpicSkins = require(script.Parent.EpicSkins)` at the top, and `EpicSkins.add(DESIGNS)` on the line **before** `MoreSkins.add(DESIGNS)` (the older test counts on that order).
2. **`src/client/Paint.luau`**, in `cover`: `local EpicSkins = require(Shared.EpicSkins)` at the top, and
   `local name = EpicSkins.sheet(skin.sheet, part, model, folder) or MoreSkins.sheet(skin.pattern, Paint.sheetOf(part, model), folder)`.
   This picks `Tusk`, `TuskDented` or `TuskSmashed` by the name of the piece ("PackerDentedBodyProp").
3. **`src/client/Rewards.luau`**, in `Rewards.news`: a vehicle's skin with a surface of its own is called "EPIC PACKER PAINT". Without this the case says "EPIC PACKER", as if it gave the vehicle.
4. **`tests_pure/rewards_rules.spec.luau`, `rewards_screen.spec.luau`**: two small things that follow from it.

**Other branches from today that change the same files:** `cloud/legendary-guns` changes `Skins.luau` and `client/Rewards.luau`. Merging the two was tried: one conflict, in `Skins.luau`, right after the list of designs. Keep both sides, with `EpicSkins.add(DESIGNS)` still before `MoreSkins.add(DESIGNS)`. In `tests_pure/legendary_guns.spec.luau` the pretend `Parent` of `Skins` then needs `EpicSkins = "EpicSkins"` beside `MoreSkins`, or twelve of its tests fail for want of it. With both done, all tests on skins and guns pass. `cloud/real-sounds` shares no file with this one.

**Only on the Mac:** the case opening, the pickers at the armory and the garage, the ADMIN panel. Wherever one of them draws a skin by itself and not through `Paint.put`, it needs the same line as in 2. `assets/paints_epic/icons/<Id>.png` has a picture of each, 1024 x 512 with a clear background, if they want one.

## The pictures
122 to upload as **images** (`python3 tools/make_epic_paints.py list` shows them, without the 18 in `icons`).

| | Color | Normal | Roughness, metalness, glow |
|---|---|---|---|
| Sidearm, Shotgun | 4096 | 4096 | 2048 |
| Rifle | 2048 | 2048 | 2048 |
| Vehicle, whole | 4096 | 2048 | 2048 |
| Vehicle, dented or smashed | 2048 | 1024 | 1024 |

1. **Look at the size that arrives.** The sidearm and the shotgun use a small part of a shared picture, so they need the 4096. Roblox announced 4K textures for published games on Jan 30, 2026, but some ways to upload still make an image smaller. Nobody has tried it here. At 1024 those two would be soft: then try another way to upload before giving up on the size.
2. Write `assets/paints_epic/ids.json`: `{"Marquee": "rbxassetid://...", "Marquee_Normal": "..."}`, by file name without `.png`.
3. `python3 tools/make_epic_paints.py model`, **after** `make_paints.py model` and `make_more_paints.py model`. It says what was left out.
4. `Lure_Glow` and `Embers_Glow` go in only with `--glow`, as the glows of the last batch. Do with these what worked for those.

## To look at in Studio
1. Each gun in the hand, before the eyes, on the back and lying about. First SUNKEN and PAYLOAD (a lot of metal: too bright or too black?) and MARQUEE in a dark corridor.
2. **The trigger on all twelve.** They were drawn on the guns with the old triggers. The new ones are said to have the same layout, so it should fit. Look for stretched or foreign color there.
3. Each vehicle whole, dented, smashed and mended, doors open, turret turning. Writing must read the right way on both sides. Wheels, cabin and glass stay as they are.
4. A case that gives one for a gun and one for a vehicle, then PUT IT ON, then another vehicle: that one must not have it.
5. Four players with different ones, on a phone: frame rate and memory. If it is heavy, make the color of the vehicles 2048 first.
6. The full test run.

## The numbers
211 skins: 81 standard, 106 rare, 21 epic, 3 legendary. The odds have not moved. Worked out with the game's own modules, 1,000 players, about 390 salvage a win: the first epic comes after about 10 wins, two of them in the first 20, and all 21 after about 210. A vehicle's skin comes only once that vehicle may be driven. This replaces the line on epics in `docs/CASE_RULES.md` ("the thin one").

## Tests
Each test file by itself: 1,438 pass. 13 fail, and the same 13 fail without this batch (7 in `hunt_hud`, 2 in `silo_field`, one each in `game`, `hideouts`, `map`, `pointer`). `epic_skins.spec.luau` has 7 new ones.

## The three new legendary guns
None of these fits Vesper, Halberd or Breakwater: a surface is drawn for one model's layout. Those have their own.
