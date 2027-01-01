# A reason to come back: salvage, the vehicles in order, cases and skins

Written in the cloud on Dec 31, 2026 for the Mac. Branch `cloud/salvage-and-cases`, made from `mac/machines` (version 62), because the newer code is only on the Mac. Almost all of it is new files. **Nobody has seen it in Studio yet. Do not publish it until Samuel says so.**

## What Samuel asked for
- Everybody starts with one vehicle, the **Packer**. He confirmed it.
- Salvage goes to the next vehicle by itself, in a set order. Those with a turret come near the end, the **Roadster** is last.
- A **case for every game won**: skins for guns and vehicles, and a few legendary guns with their own look, their own sound and "like 5 or 10% better" stats.
- Progress is on the main menu. It is also under the card between two days and at the end of a game.

## How it plays
| Order | Vehicle | Salvage | | Order | Vehicle | Salvage |
|---|---|---|---|---|---|---|
| 1 | Packer | free | | 7 | Anvil | 1,100 |
| 2 | Bandit | 150 | | 8 | Ridgeback (gun) | 1,400 |
| 3 | Drover | 300 | | 9 | Bulwark (turret) | 1,800 |
| 4 | Outrider | 450 | | 10 | Goliath (turret) | 2,300 |
| 5 | Unit 07 | 650 | | 11 | Roadster | 3,000 |
| 6 | Longhaul | 850 | | | all of them | 12,000 |

Salvage: a day played to its end 10, held 25 more, each of EON's plugs brought home 12, work in the base up to 15 a day, a revive 3 (five a day), the last night 30, the game won 100, the first day of each date 50, each daily order 15, a whole game with a newcomer 50. With a friend in the crew a fifth more. A lost day is about 37, a lost game 75, a won one about 390.

Case: since Jan 1 60% standard, 27% rare, 10% epic, 3% legendary, each skin for one gun or one vehicle, and none twice (`docs/CASE_RULES.md`). Cases are only won, never sold.

**Only the wheel is locked.** Anybody may ride in anything. The army truck and the town's four cars stay free for everybody, so a new crew of any size can get to every hunt. The one thing that was free and no longer is: driving the Roadster.

## The files
New, take them as they are:

| File | What it is |
|---|---|
| `src/shared/Salvage.luau` | order, costs, pay. **`Salvage.DEFAULT` is the starting vehicle, one line** |
| `src/shared/Skins.luau`, `src/shared/Cases.luau` | the skins, the odds |
| `src/server/RewardStore.luau` | the save, a store of its own (see below) |
| `src/server/Rewards.luau` | pays, unlocks, opens cases |
| `src/server/Legendary.luau` | the 5% of a legendary gun |
| `src/client/Rewards.luau` | menu, cards, case, gun sounds |
| `src/client/Paint.luau` | puts the skins on, and says "Locked" on a door handle |
| `tools/make_paints.py`, `assets/paints/*.png` | the surfaces |
| `tests_pure/rewards*.spec.luau` | 37 tests |

### The hooks: six old files, by function
`git diff a15d7ca origin/cloud/salvage-and-cases -- src/server/Car.luau src/server/Truck.luau src/server/Sidearm.luau src/server/init.server.luau src/client/init.client.luau src/client/Menu.luau > /tmp/hooks.patch`, then `git apply --3way /tmp/hooks.patch`. What does not apply, by hand:

1. **`server/init.server.luau`**: `local Rewards = require(script.Rewards)`, and `Rewards.start(round)` right after `Ranks.start(round, room)`.
2. **`server/Truck.luau`, `board`**: once `index` is known and before the seat is taken, give up if the seat is the `DriverSeat` and `not Salvage.mayDrive(player:GetAttribute("DriveTier"), self.spec.kind)`. Require `Shared.Salvage` at the top.
3. **`server/Car.luau`, `freeSeat` and `board`**: `freeSeat` takes a third argument `mayDrive` and passes over the driver's seat without it. `board` works it out once with the kind `"Roadster"` and passes it both times. How the Roadster drives is not touched.
4. **`server/Sidearm.luau`, `judge`**: in the blow that goes to `strike`, `much = Legendary.hit(player, gun, much, target.takesBlow)`. Require `Legendary` at the top.
5. **`client/init.client.luau`**: `require(script.Rewards).start(round)` just before `local menu = require(script.Menu)`.
6. **`client/Menu.luau`, `draw`**: after `looksPanel.Visible = ...`, `player:SetAttribute("MenuDrawer", drawer)`.

If something else can put a player into a driver's seat (a seat swap, for one), it needs the same question as 2.

### The save
It does **not** use `SaveStore.luau`. That one writes only the fields it knows, so an old server still running after a publish would wipe new ones. `Rewards` is a data store of its own (`RewardsTest` in Studio) which old servers never touch, and a server leaves alone any save with a higher `VERSION` than its own. So nothing needs to be shut down for this update. While somebody's save cannot be read, nothing is locked for them.

### The surfaces
`assets/paints` has 36 pictures, ready for upload as **images** (not decals). The first 16 matter: `Air Rifle LastWord Nightjar Thunderhead Car` and the ten vehicles by name. The 20 `...Dented` and `...Smashed` can come later; until then a hurt vehicle is only tinted.
1. Upload them, and write `assets/paints/ids.json`: `{"Air": "rbxassetid://...", "Packer": "rbxassetid://..."}`, by file name without `.png`.
2. `python3 tools/make_paints.py model` writes `src/shared/Paints.model.json`. It takes the other three maps of each model from `assets/roblox_ids.json` and says what it left out.

It works before the upload too: then the old surface is only tinted, and the legendary guns have their sound, lamps and stats but not their pattern. `assets/paints/guns.jpg` and `vehicles.jpg` show how it should look.

## To look at in Studio
For a test, `RewardsOpen = true` on Workspace lets everybody drive everything (Studio only). `HuntSkip` "Win" and "Lose" end a day.

1. **The vehicles stand where players can get at them.** They come from the test lot, so `Config.TestLot` has to stay on when this goes live, or the vehicles need another place to stand.
2. A new player: the Packer's door says Drive. The Bandit's says "Locked  0 of 150", and the wheel stays shut. Riding along works everywhere.
3. A hunt with the Packer: out, plugs, the core on its bed, home. It counts only if what `addKind` makes is in `TownCars.all()`.
4. A day lost and a day won: the line under the card has room there, on a phone as well, and is not under the XP card.
5. The menu: the line at the bottom right, the panel, and that it goes when CHARACTER or JOIN A CREW is open. The menu may have changed since version 62.
6. A won game, then the menu: the case is there within ten seconds. Open it, put it on.
7. Each legendary gun: in the hand, before the eyes, on the back, and its sound. **Nobody has heard the sounds.** They are the game's own recordings at another speed (`SHOTS` in `client/Rewards.luau`).
8. Paint on a vehicle, also dented, smashed and repaired. If the hurt pieces are not called `<Name>Dented...Prop`, tell `Paint.sheetOf`.
9. Leave in the middle of a day and come back: the salvage is there.
10. The full test run. Here the older tests ran with a stand-in for Lune, before and after the change, with the same result: 1,368 pass, and the same 20 fail either way, most likely because of the stand-in.

## Left out on purpose
- No wrecks that look better with each step. The menu's bar does that job.
- No sign when salvage is earned in the middle of a day. Samuel wants little on the screen.
- Nothing after the Roadster yet. Salvage still counts, but there is nothing left to open with it.
