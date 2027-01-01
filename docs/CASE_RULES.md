# The case rules: one skin for one thing, no repeats, and the epic tier

> Jan 1, later: all of today is together on `cloud/jan1-all`. Go by `docs/JAN1_ALL.md`. This one is for the details.

Written in the cloud on Jan 1, 2027, for the Mac. Branch `cloud/skins-and-case-rules`, made from `cloud/salvage-and-cases` (f9b1241), so without the Mac's fixes to Cases, Rewards, the menu and the garage. The twelve new designs are on it too (`docs/MORE_SKINS.md`). **Nobody has seen or heard any of it in the game. Samuel's yes is needed before it is published.**

## What Samuel asked for, Jan 1
- "Instead of unlocking a skin for every vehicle or every gun, maybe it should only unlock for one item."
- "each tier stays the same odds, for example legendary 3%, but once you roll a tier ... you don't get the duplicate legendary or duplicate epic. It removes it from the pool."
- "the legendary gun skins selected should be epic category. Legendary needs a new blender model."
- The odds, and he said "Sounds right": **60 standard, 27 rare, 10 epic, 3 legendary**.

## What is ours, not his, and where to change it
| What | Where |
|---|---|
| A case gives paint only for vehicles they may drive already | `Cases.ONLY_UNLOCKED` |
| With nothing new left in a tier the case pays 40, 80, 120 or 200 salvage. The other tiers' odds do not move | `Cases.AGAIN` |
| Only a legendary hits harder, by 5%. AIR GAP, REENTRY and ZERO DAY are epic: own look, own sound, no boost | `Skins.BOOST` |
| LAST WORD, NIGHTJAR and THUNDERHEAD stay legendary for now | `Skins.TO_EPIC`, see below |
| Epic is violet | `TINT` in `client/Rewards.luau` |

## How it works
- A design for vehicles is written once (slot `"Vehicle"`) and `Skins.luau` makes one skin of it for each vehicle in `Salvage.ORDER`: `VehicleTan` becomes `PackerTan`, `BanditTan` and so on. A new vehicle there gets its paints by itself.
- **Nobody loses anything.** The old ids are in `Skins.OLD`. No case gives them any more, but whoever has `VehicleTan` has it on every vehicle, as before, and none of those eleven comes out of a case for them again. They keep wearing it until they choose something else for a vehicle. The army truck and the town's cars take only these old ones.
- The save has the same form and the same `VERSION`: ids are words, and there are new words. A server from before the update leaves them alone.
- `Skins.paint(player, kind)` says what goes on a vehicle of this kind. Use it wherever a vehicle gets its `Paint`.
- `CaseNews` is now `{ number, id, rarity, salvage }`. `id` is `""` when there was nothing new.

## The numbers
Worked out with the game's own modules, 2,000 players, one case for each win, about 390 salvage for a win.

| | With the twelve | Without them |
|---|---|---|
| Skins | 193: 81 standard, 106 rare, 3 epic, 3 legendary | 81: 39, 39, 0, 3 |
| First legendary | after 34 wins on average, half of the players by 24, nine in ten by 76 | the same |
| All three legendaries | 101 wins on average | the same |
| All three epics | about 30 wins. After that epic pays 120 salvage | there are none |
| Cases with nothing new in the first 20 wins | 1 in 100 | 1 in 10, all of them epic |
| Everything | about 390 wins | about 200 |
| Standard used up, with the Packer alone | 35 wins | 15 wins |
| Rare used up, with the Packer alone | 97 wins | 33 wins |

So **epic is the thin one**: three skins for ten cases in a hundred. It fills up when the three old legendaries move there. Do not take all three epics out of `MoreSkins.IN` without moving those.

Nothing promises a legendary after a long dry run. That is as Samuel was told.

## Moving an old legendary to epic
When guns with a model of their own are in, set `LastWord`, `Nightjar` or `Thunderhead` to `true` in `Skins.TO_EPIC`, each by itself. From then on it is epic: it comes out of the epic tier, is violet, and **loses the 5%, also for those who have it**. They keep the gun, its look and its sound, and nothing in a save changes. Tell Samuel before, because his testers may own one. Do not move all three before at least one new legendary is in, or that tier is empty and pays salvage.

## A legendary with its own model
Done, for three guns: `docs/LEGENDARY_GUNS.md`. What is under "Still to write" here is written there. A design in `Skins.luau`:

`{ id = "...", slot = "Rifle", name = "...", rarity = "Legendary", color = ..., model = "AirRifleTwo", sounds = { ..., ... } }`

- `model` is the name of its pieces in `src/server/Models`, as `AirRifle` is for the plain one. `sheet` and `glow` can be left out. The boost comes by itself from being legendary.
- `Paint.luau` leaves such a gun alone, because its surface is its own. The case, the menu, the save and the sounds work as they are.
- **Still to write**, with the first such gun:
  1. `server/Items.luau`, `build`: where it takes `ItemKinds.Models[item.kind]`, take the `model` of the skin the player has on for that gun, if it has one. The gun has to be built again when they change the skin.
  2. `server/Items.luau`, `Props.share`: add its name, so that the clients get it.
  3. `client/GunView.luau`: the pieces that move are found by how their name starts (`gun.slides`). Give the new model the same names for the same pieces, or list them for it. Check where the shot and the flash come from too: that is set for the plain gun.

## The hooks
New files, take them as they are: the five of `docs/MORE_SKINS.md`. `Cases.luau` and `Skins.luau` are changed all over: take these and put your own fixes back in. For the rest:

`git diff origin/cloud/salvage-and-cases origin/cloud/skins-and-case-rules -- src/server/Rewards.luau src/client > /tmp/hooks.patch`, then `git apply --3way /tmp/hooks.patch`. By hand:

1. **`server/Rewards.luau`**
   - what goes to the client: `owned` from `Skins.has` over `Skins.LIST` and `Skins.OLD`, and each slot's attribute from `Skins.on`
   - opening a case: `Cases.roll(random, skins, tier)`. Without a `skin` in the answer nothing is added to the save but the salvage
   - `Wear`: `Skins.has`, and the skin's `slot` must be the one asked for
   - whoever takes the wheel: `Paint` from `Skins.paint(player, kind)`, with the kind read when they sit down
2. **`client/Paint.luau`**: a vehicle's skin is one whose slot is not in `Skins.GUNS`. Guns are watched over `Skins.GUNS`. A skin with a `model` paints nothing. And the three lines of `MORE_SKINS.md`.
3. **`client/Rewards.luau`**: the skins page has five lines now: three guns, which vehicle, and the paint of that one. The words of a case come from `Rewards.news`. If the menu was changed in version 83, keep its look and take `Rewards.vehicles`, `Rewards.choices`, `Rewards.news` and the fourth and fifth line.
4. **The garage** (only on the Mac): where a vehicle gets its `Paint` from the attribute `SkinVehicle`, or from `Skins.attribute("Vehicle")`, use `Skins.paint(player, kind)`. Otherwise a spawned vehicle is plain.
5. **The ADMIN panel** (only on the Mac): "every skin" has to go over `Skins.LIST`, and a new skin is for one vehicle. Look for other uses of `SkinVehicle` too.

## To look at in Studio
1. A won case, each tier: the words, the color, and PUT IT ON for a vehicle. Then drive that one, and another one: only the first has it.
2. A save from before the update that has an old vehicle paint: still on everything.
3. The skins page with the ADMIN switch for every skin, on a phone as well: up to 15 choices in one line, one press each.
4. The same vehicle from the garage.
5. The full test run.
