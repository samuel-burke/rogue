# More skins: the twelve designs Samuel picked

Drawn and written in the cloud on Jan 1, 2027, for the Mac. Made from `cloud/salvage-and-cases` (f9b1241), so without the Mac's fixes to Cases and Rewards. Samuel picked these from pictures: "air gap, reentry, zero day are awesome. Build those", "All the rares are fine", "All the two tones and plain paints are good too". **Nobody has seen or heard any of it in the game. His yes is needed before it is published.** The numbers are those on his pictures, so three are missing.

## The one switch
`MoreSkins.IN` in `src/shared/MoreSkins.luau` has all twelve. Take a number out and that design is gone: in no case, no sound loaded, no picture needed. That is safe later too: who won it keeps it in the save and sees the plain one.

| No. | Name | For | How rare | Pictures to upload |
|---|---|---|---|---|
| 1 | AIR GAP | Sidearm | Legendary | `AirGap*` (4, and `_Glow`) |
| 3 | REENTRY | Rifle | Legendary | `Reentry*` (4) |
| 4 | ZERO DAY | Rifle | Legendary | `ZeroDay*` (4, and `_Glow`) |
| 7 | SPLINTER | all guns, all vehicles | Rare | `Splinter*` (33) |
| 8 | CONTOUR | all guns, all vehicles | Rare | `Contour*` (33) |
| 9 | SCRAPYARD | all guns, all vehicles | Rare | `Scrapyard*` (33) |
| 10 | CARBON | all guns | Rare | `CarbonAir`, `CarbonRifle` |
| 11 | PATROL | vehicles, two paints | Rare | none |
| 12 | RESCUE | vehicles, two paints | Rare | none |
| 13 | SAGE | all guns, all vehicles | Standard | none |
| 14 | SLATE BLUE | all guns, all vehicles | Standard | none |
| 15 | SIGNAL ORANGE | all guns, all vehicles | Standard | none |

The odds are not touched: legendary stays as rare as `Cases.ODDS` says (3 in 100 on the Mac, as Samuel wants), and the new ones share it. A legendary gun hits 5% harder, as the first three do. How many skins that is, and for what, is in `docs/CASE_RULES.md` if that is on this branch.

## The files
New, take them as they are: `src/shared/MoreSkins.luau`, `src/client/MoreShots.luau`, `tests_pure/more_skins.spec.luau`, `tools/make_more_paints.py`, `assets/paints_more/*.png`.

### The hooks: three old files
`git diff origin/cloud/salvage-and-cases origin/cloud/more-skins -- src/shared/Skins.luau src/client > /tmp/hooks.patch`, then `git apply --3way /tmp/hooks.patch`. By hand:

1. **`shared/Skins.luau`**
   - at the top: `local MoreSkins = require(script.Parent.MoreSkins)`
   - in `export type Skin`: `pattern: string?, accent: Color3?,`
   - just before `Skins.LIST = LIST`: `MoreSkins.add(LIST, Skins.BOOST)`
2. **`client/Rewards.luau`**, right after the loop that puts `SHOTS` into `GunSound.SOUNDS`: `require(script.Parent.MoreShots).add(GunSound.SOUNDS)`
3. **`client/Paint.luau`**, in `cover`
   - at the top: `local MoreSkins = require(Shared.MoreSkins)`
   - where `name` is worked out, `Paint.sheetOf(part, model)` becomes `MoreSkins.sheet(skin.pattern, Paint.sheetOf(part, model), folder)`
   - the line after: `local color = MoreSkins.color(skin.color, skin.accent, part)`, and below it `color` in place of `skin.color` (the painted one and the tinted one)

Nothing on the server changes. The save does not change.

## The pictures
1. Upload them as **images** (115: 14 for the guns 1, 3 and 4, 99 for the three patterns, 2 for carbon), and write `assets/paints_more/ids.json`: `{"AirGap": "rbxassetid://...", "AirGap_Normal": "..."}`, by file name without `.png`.
2. `python3 tools/make_more_paints.py model` after `make_paints.py model`. It adds to `src/shared/Paints.model.json` and needs the ten vehicles in `assets/roblox_ids.json`, as that one does.
3. What is missing does no harm. A legendary gun without its `_Normal`, `_Roughness` and `_Metalness` takes those of the plain gun. A pattern without the `...Dented` or `...Smashed` one shows plain paint there, in its main color.
4. `_Glow` is for `SurfaceAppearance.EmissiveMaskContent`, live in published games since February 2026. `model --glow` writes it. Nobody has tried whether our Rojo takes that property: if it does not, leave `--glow` out, and the lines are painted light and do not shine in the dark.

To draw them again: `TEN=<folder of the ten vehicles> python3 tools/make_more_paints.py pictures [name ...]`. It needs numpy, scipy and pillow.

## To look at in Studio
1. 1, 3 and 4 in the hand, before the eyes, on the back, and lying about. White and steel may look too bright in the base's light. REENTRY has the finest detail: look at it close up.
2. **The sounds. Nobody has heard them.** They are the game's own recordings at other speeds, two at once (`MoreShots.SHOTS`). Each should be told from the others of its kind with closed eyes, and a long burst of 3 or 4 must not tire.
3. Patterns on a whole, a dented, a smashed and a mended vehicle, and on the Roadster with a door open.
4. 11 and 12: the doors are the other color, also on a hurt one and on the Roadster.
5. A case that gives one of them: the name fits the box, and a pattern says "RARE RIFLE PAINT".
6. The full test run.
