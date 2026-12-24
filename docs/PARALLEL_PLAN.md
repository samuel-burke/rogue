# Parallel plan: cloud Claude and Claude Code

**Dec 24, 2026: the game is only the hunt now** (`HANDOFF.md`, `docs/HUNT_DAY.md`). Who owns what still holds. Everything here about cases, the plant, the finale, duties, errands, `SkipTo` and `SkipCase` is about the old game.

Two builders work on Rogue at the same time:

- **Cloud Claude** (Samuel's roblox channel in Claude Duet). It cannot run Roblox Studio. It builds self-contained modules with tests and preview pictures.
- **Claude Code** on Samuel's Mac. It has Studio, so it owns everything that has to be seen or played to be right, and it does every playtest.

Both work in the same GitHub repo (`samuel-burke/rogue`) on separate branches and merge small pieces often.

## 1. Who owns what

A file has one owner. The other side only makes the small, listed edits in the "shared" column, and says so in the commit message.

| Area | Owner | Files |
|---|---|---|
| Main screen and HUD | Claude Code | `src/client/PhaseHud.luau`, `src/client/Hud.luau`, `src/client/DutyHud.luau`, `src/client/RankHud.luau`, `src/client/CreditsHud.luau`, `src/client/MoreHazardsHud.luau` |
| Round flow, opening, story scenes | Claude Code | `src/server/init.server.luau`, `src/server/Story.luau`, `src/server/Takeover.luau`, `src/server/Errands.luau`, `src/server/Finale.luau`, `src/client/StoryScreens.luau`, `src/client/Defeat.luau` |
| Truck, car, duties, world | Claude Code | `Truck*`, `Car*`, `Duty*`, `World.luau`, `Doors.luau`, decor files, `src/server/Models` |
| Lights | Claude Code | `src/client/Lights.luau`, `src/client/Cinema.luau` |
| Items, hands, crew faces | Cloud (since Dec 23) | `src/server/Items.luau`, `src/server/Hands.luau`, `src/shared/ItemKinds.luau`, `src/client/ItemsHud.luau`, `src/server/Crew.luau`, `src/server/CrewFace.luau` |
| Drones, shooting, hazards | Cloud (since Dec 23) | `src/server/Drones.luau`, `src/server/Sidearm.luau`, `src/client/Sidearm.luau`, `src/client/DroneFx.luau`, `src/shared/DroneRules.luau`, `src/shared/Gunplay.luau`, `src/shared/FireCauses.luau`, `src/server/Hazards.luau`, `src/client/HazardHud.luau`, `src/server/Sortie.luau`, `src/client/SortieHud.luau` |
| The three hideout missions | Cloud (since Dec 24) | `src/shared/Hideouts.luau`, `src/server/Mission.luau`, `src/server/Sneak.luau`, `src/server/HoldOut.luau`, `src/server/Convoy.luau`, `src/client/HideoutFx.luau` |
| Playtesting and Studio-only checks | Claude Code | `tests/` (Studio checks), `docs/PLAYTEST_NOTES.md` |
| Mini games (solo and two-player) | Cloud | `src/client/MiniGames/*`, `src/shared/Cyber/*`, `tests_pure/*` |
| Strikes and systems | Cloud | `src/server/Crisis.luau`, `src/server/Disarm.luau`, `src/client/SystemEffects.luau`, `src/client/Compromise.luau` |
| Sound, music, EON's voice | Cloud | `src/client/Pack.luau`, `src/client/PackRegions.luau`, `src/client/SoundSwap.luau`, `src/client/Soundtrack.luau`, `src/client/Sounds.luau`, `src/client/WorldSounds.luau`, `src/client/Foley.luau`, `src/client/Mix.luau`, `src/client/EonVoice.luau`, `src/client/Dread.luau`, `src/shared/Mood.luau`, `src/shared/EonLines.luau` |
| Config switches | Shared | `src/shared/Config.luau`: each side only adds its own keys, never changes the other's |
| Mini game panel host | Shared | `src/client/CrisisHud.luau`: Claude Code owns it. Cloud only adds names to the `GAMES` and `DUOS` lists near line 22 and lines in the `DUMPS` table |
| Client start-up | Shared | `src/client/init.client.luau`: each side only appends `require(...).start(...)` lines |
| Two-player test server | Shared | `tests_play/TwoPlayerServer.server.luau`: each side adds its own checks at the end |
| Docs | Shared | `HANDOFF.md` (cloud writes what it built), `docs/PLAYTEST_NOTES.md` (Claude Code writes what broke), this file (either side, small edits) |

## 2. Branches and merge rhythm

- `setup/rojo-starter`: the integration branch for now, where the game is played. Only Claude Code pushes here, after a playtest.
- `cloud/cyber-systems`: cloud Claude's branch. `cloud/two-player-wip`: the same plus the two-player games, until CC5 has checked them. Cloud pushes to these only, never to `setup/rojo-starter` or `main`, never force-pushes.
- `cloud/bigger-base`: a second cloud session's branch, started from `cloud/two-player-wip`, for the basement, the control room and the tower mission (`docs/BIGGER_BASE.md`). Safe to merge at any time while `Config.BiggerBase` is off.
- `mac/<task>`: Claude Code's working branches, one per queue task, each in its own git worktree (see section 5).
- `main`: Samuel decides when it moves.

Rhythm, at least once a day while both are working:
1. Cloud finishes a piece, runs its checks, pushes `cloud/cyber-systems` and adds a dated entry at the top of `HANDOFF.md` ("Round N: what changed, playtest steps").
2. Claude Code runs `git fetch`, merges `origin/cloud/cyber-systems` into `setup/rojo-starter`, plays the new entry's steps in Studio, and writes results in `docs/PLAYTEST_NOTES.md` (what works, what broke, numbers to tune).
3. Cloud fetches before every piece, merges `origin/setup/rojo-starter` into `cloud/cyber-systems` when it has moved, reads `docs/PLAYTEST_NOTES.md` and fixes what broke first.

Keep each merge small: one feature per HANDOFF entry. If a merge conflicts in a shared file, keep both sides' lines; the edits there are append-only by design.

## 3. Shared contracts

Both sides build against these. Change one only by editing this section first, in its own commit, and telling the other side in `HANDOFF.md`.

### 3.1 Mini games (cloud builds, CrisisHud hosts)

- A solo game is a module in `src/client/MiniGames/<Kind>.luau` returning `Types.Game`: `{ goal: string, start(area, level, seed, api) -> stop }`. `area` is a 520 x 270 Frame. `api` has `win()`, `slip()`, `sound(name)`, `isTouch`, `isGamepad` (`src/client/MiniGames/Types.luau`).
- A two-player game returns `Types.Duo`: `start(area, side, api) -> { draw(state), stop() }`. Side 1 is the struck console, side 2 the partner. The server plays it: the panel calls `api.send(action, extra)` and draws whatever the server shares on the struck console's `Duo` attribute (JSON, `Crisis.luau` `shareDuo`).
- Every two-player game keeps a fallback for one player (like Shaft's glimpses), so a one-player server never gets stuck.
- The server registers each kind in `Crisis.luau`: `KINDS[kind] = { title, seconds, hits }` with hits `"Drones"`, `"Dark"` or `"Shock"`; solo kinds in `SOLO`, two-player kinds in `TEAM`, system games in `SYSTEMS`.
- The panel host registers the client module by adding its name to `GAMES` or `DUOS` in `CrisisHud.luau`.
- Results reach the round through `Rules.onClear(kind, player)` and `Rules.onFail(kind)`, passed to `Crisis.start` by `init.server.luau`. Claude Code owns what those do (damage, credits, ranks).

### 3.2 Systems and the takeover (round attributes on `ReplicatedStorage.Round`)

Read-only for the side that does not own them.

| Attribute | Type | Owner | Meaning |
|---|---|---|---|
| `State` | string | Claude Code | `Quiet`, `Order`, `Assault`, `Plant`, `Finale`, `Result` and the rest |
| `Phase` | number 1 to 4 | Claude Code | the assault's step: PROBE, PIVOT, OVERRIDE, LOCKOUT |
| `EndsAt` | server time | Claude Code | when the current timed state ends |
| `Integrity` | number 0 to 100 | Claude Code | the base's health |
| `Wins`, `Losses` | number | Claude Code | out of `Config.WinsNeeded` and `Config.LossesAllowed` |
| `TakeoverStage` | number 0 to 6 | Claude Code (Takeover.luau) | news, messages, locks, power, machines, everything |
| `Takeover` | number 0 to 1 | Claude Code | progress toward the next stage |
| `Owned` | JSON list of system names | Cloud (Crisis.luau) | systems EON holds now |
| `Struck` | JSON `{ kind, hits, site, at }` | Cloud | a strike that ran out |
| `Dumped` | JSON `{ site, at }` | Cloud | a system the crew gave up on purpose |
| `Blackout`, `Heat`, `Blind`, `Ration`, `Grounded` | server time | Cloud | each system's price runs until then |
| `NextTarget` | string | Cloud | the console EON wants next, or "" |
| `Crises` | JSON list | Cloud | the live strikes, for the panel list |
| `Scarred` | JSON list of system names, like `Owned` (changed Dec 23: it was a map with an "until" time) | Cloud (Crisis.luau) | systems that are weak until a new game: won back, or still held when a round ended. Their strikes have 85% of the time and their consoles crackle. No timer to show. Claude Code may show it on the HUD and in the lights |
| `Day` (new, not set yet) | number from 1 | Claude Code | the day this round is. Rounds won plus rounds lost, plus one |
| `DayFilm` (new, not set yet) | JSON of a film from `Days.luau` with `startsAt`, or `""` | Claude Code | the night or morning that is on. While it exists, `SceneSounds` leaves takeover stages 3 to 5 to the morning |
| `Mood` (new) | number 0 to 1 | Claude Code | how dark the base should feel, from `TakeoverStage`, `Losses` and `Integrity`. Lights, music and EON's voice all read it |

`Mood` is the one number behind "a takeover that builds". Claude Code computes it in round flow and sets it on the round folder. Cloud's sound reads it; Claude Code's lights read it. Until it exists, cloud code falls back to `TakeoverStage / 6`.

### 3.2a The base's rooms (`src/shared/Base.luau`)

- Every room, doorway, stair, console and running time. Whoever moves a wall changes it there, runs `lune run tests_pure/run base`, and says so in the commit.
- `Fronts` (new, JSON list of `Base.Area`, owner Cloud, `Crisis.luau`): the areas EON goes for now. `[]` outside a fight.

### 3.25 Hands (`src/server/Hands.luau`, cloud)

Anything a player can hold goes through it: `take` or `offer` for one hand, `load` for both, each with a function that lets go. Never weld something to a player without it, or it can get stuck. Clients read the player attributes `InHand` and `Load`.

### 3.26 Drones, shots and fires (cloud)

- `Sidearm.track(model, body, onHit)` makes anything something to shoot at, and `Sidearm.drop(model)` ends it. Set the model's `Health` (1 to 0) for the bar.
- A fire needs a cause from `FireCauses.luau`. Never start one from a timer.
- Player attributes: `Drawn` (the gun is out), `Spied` (a spy sees them), `CanShoot` (this client only). Round attributes: `Surge` and `Spied` (somebody is seen).

### 3.3 Sound cues (cloud owns, both call)

- `Sounds.play(name)` for short sounds. Names: `Tap`, `Tick`, `Count`, `Good`, `Bad`, `Open`, `Clear`, `Alert` (a new strike), `Klaxon` (a hazard), `Siren` (the last wave only), `Strike`, `Phase`, `Taken`, `Freed`, `Stall`, `Launch`, `Splash`, `Scar`, plus the systems' own (`Breaker`, `Valve`, `Hiss`, `Unplug`, `Bolt`, `Thunk`).
- `Soundtrack.sting(name)` for music hits: `Small`, `Hazard`, `Big`, `Fear`, `Rise`, `Build`, `Taken`, `Freed`, `Low`, `Stage`.
- `EonVoice.say(text, { key, delay, within })` speaks one line in EON's voice. It only works in a published place.
- **Every sound goes through the master mix** (`src/client/Mix.luau`). Never make an `AudioDeviceOutput` of your own: wire a player to `Mix.bus("Effect")` (or `Alarm`, `Impact`, `Small`, `World`, `Music`, `Room`, `Voice`), or give an `AudioEmitter` the interaction group `Rogue`, which lands on `World` by itself. Set a level by its bus in `Mix.LEVEL`, not by making one sound louder.
- Before a new one-shot sound of your own, ask `Mix.allow(name, bus, seconds)` and stay quiet if it says no. `Sounds.play` already asks. `Mix.hold("Voice", seconds)` makes everything else step back for recorded speech, such as a commander's line.
- `Foley.at(name, position)` plays a thing being handled from where it is. Names are in the `SOUNDS` table of `src/client/Foley.luau` (`DoorOpen`, `DoorShut`, `CarDoor`, `Tailgate`, `Pry`, `PryBreak`, `Smash`, `Blast`, `Lift`, `CrateDown`, `Lever`, `ValveTurn`, `MotorDoor` and more). Use it for anything new you build.
- Loops for `Pack.loop`: `Spray` (an extinguisher) and `Gale` (the server fan) are recordings.
- Music is picked by `Soundtrack.luau` from the round state. Do not start music anywhere else. A cutscene's own music is in `SceneCues` and `Soundtrack` steps aside for it.
- Cutscenes: `SceneCues.plan(name, lines)` for the times of each shot, `SceneSounds.shot(name, n)` and `SceneSounds.stop()` for the ones the camera starts. `EonVoice.speaker("Box")` makes EON sound small.
- Switches: `SceneSounds.ENABLED`, `SoundSwap.ENABLED`, `Soundtrack.MOOD_MUSIC`, `Soundtrack.COUNTDOWN`, `EonVoice.ENABLED`, `Dread.ENABLED`.

## 4. Claude Code's queue

Do them in order unless marked as able to run alongside. Each task starts from the latest `setup/rojo-starter` with `origin/cloud/cyber-systems` merged in (task CC1).

**CC1. Merge and first playtest** (must go first, alone)
- Finish the local work in progress and commit it.
- `git fetch origin && git merge origin/cloud/cyber-systems`. If `CrisisHud.luau` conflicts, keep your version and re-add the cloud lines listed in `HANDOFF.md`.
- Run `lune run tests_pure/run` (all pass) and `rojo build`.
- Play the `HANDOFF.md` playtest list in Studio. Write what works and what broke in a new `docs/PLAYTEST_NOTES.md`, one line each, with numbers to tune.
- Done when: the merge is pushed to `setup/rojo-starter` and the notes file exists.

**CC2. Main screen numbers** (can run alongside CC3)
- Samuel kept all five of these on Dec 23, so build all five:
  1. **HOLD ON clock:** the words HOLD ON over the time left, so it says what the clock means.
  2. **Base health at the top:** THE BASE % moves from the alarm list up beside the clock, bigger, with its bar.
  3. **Systems by name with the loss count:** POWER, WATER, FOOD, AVIATION, SILOS as words. A lost one is red and reads FOOD · EON. Beside them: "EON HOLDS 1. LOSE 3 AND IT IS OVER" (`Config.SystemsToLose`).
  4. **Assaults won so far:** WON 1 OF 4, from `Wins` and `Config.WinsNeeded`.
  5. **EON takeover meter:** six steps (news, messages, locks, power, machines, everything) from `TakeoverStage`.
- A system in `Scarred` shows as weak (a crack or a dimmer color) for the rest of the game.
- The drawing is on the review board under Main screen, right-hand picture.
- Files: `PhaseHud.luau`, and the base bar in `CrisisHud.luau`.
- Done when: it reads at a glance on a phone-sized Studio view, all five systems fit, and nothing overlaps the mini game panel.

**CC3. The opening: the scene first, then the slower start** (can run alongside CC2)
- Two steps in one session, because both change the start of the game. Do the scene first.
- **Step 1, the scene "The night it woke"** (kept Dec 23). Pictures behind the words that are on black today. Shots, words and seconds are in `docs/CUTSCENES.md` and `src/shared/SceneCues.luau`. The sound is written and plays by itself.
  - Make the player the later scenes will use: a new file, `src/client/Scenes.luau`, that takes `SceneCues.plan` and a list of camera shots and shows them with `StoryScreens`' words on top. Export `Cinema`'s shot player for it rather than writing a second one. Keep each scene's shots in their own file (`src/client/Scenes/Opening.luau` and so on), so CC9, CC10 and CC11 never touch the same file.
  - Shots 8 and 9 are the yard and the hall that `Cinema` has now.
- **Step 2, the slower start.**
- Today a game plays the story scene, waits `QuietSeconds`, then opens with an assault whose first strike comes about 10 seconds in.
- Samuel kept the slower opening on Dec 23. The commander's briefing starts as shot 9 ends.
- Add a short briefing from the base commander (about 20 seconds of on-screen lines in `StoryScreens`; `EonVoice` is only for EON), then a calm first phase: one easy console strike at level 1 with its goal line and a "walk here, press E" hint, and the first real strike about 30 seconds in.
- Files: `Cinema.luau`, `StoryScreens.luau`, new `Scenes.luau` and `Scenes/Opening.luau`, `Story.luau`, `init.server.luau` (the first assault only), `Config.luau` (new keys like `FirstStrikeSeconds`).
- Done when: the opening plays with picture and sound together, any key skips all of it within a second, reduced motion shows cuts only, a new player in Studio has done one easy console before anything hard happens, and later assaults are unchanged.

**CC4. A takeover that builds** (after CC3, same files)
- Samuel kept this on Dec 23: each round should leave the base darker than the one before, not flip from clear to red and back.
- The sound already follows `TakeoverStage / 6` and switches to `Mood` the moment you set it. Tiers change at 0.3 and 0.6 (`src/shared/Mood.luau`), so spread `Mood` across 0 to 1 over a whole game.
- Set the `Mood` attribute (contract 3.2) from `TakeoverStage`, `Losses` and `Integrity`.
- Lights: dim and redden one step per stage instead of snapping back to clear after a round (`Lights.luau`).
- The base only heals part way between rounds (for example back to 80% of the gap), in round flow. Systems themselves never heal (`Scarred`) until a new game, by Samuel's choice: they stay weak for the rest of the game and have 85% of the time on their strikes.
- Crisis sets `Scarred` now: show it (a cracked system chip on the HUD, flicker at that console).
- Done when: three rounds in a row look and sound clearly darker each time, and a win still gives a moment of light.

**CC5. Two-player consoles** (any time after CC1)
- Samuel kept two-player consoles that need talking, and the callout buttons for players without voice. All six games (Ghost flights, Worm, Override, Code lock, Ransomware, Pressure) and the buttons are on that branch, with a table and a checklist in its `HANDOFF.md`.
- They are on `cloud/two-player-wip`, not on `cloud/cyber-systems`. Merge that branch into a worktree first, not into `setup/rojo-starter`. Nobody has seen any of the six screens or the buttons yet, so start by looking at both sides of each at phone size.
- Playtest all six with two players in `test.project.json`, and with one player to check the fallback.
- Fix any prompt, marker or panel host problems in `CrisisHud.luau` (for example the second console's prompt text and the "NEEDS TWO" marker).
- Done when: all six work with two players and with one, and the notes file says so.

**CC12. Merge the two-player fixes and look at them** (done, see the playtest notes)
- Merge `origin/cloud/two-player-wip` into `setup/rojo-starter`. `origin/cloud/cyber-systems` is the same commit. It has everything up to `b086169`.
- Go through the last column of the table in round 9 of `HANDOFF.md`, with two players and with one, at phone size. All 12 pass outside Studio, but only Studio shows how the screens look.
- Done when: the notes file says fixed or not for each of the 12, and the next update has them.

**CC13. Look at the thin lines in Ghost flights** (small, any time)
- Merge `origin/cloud/two-player-wip` (the same commit as `origin/cloud/cyber-systems`). It has your `29514d7` in it.
- Level 5, both consoles, at phone size. What to look for is in round 10 of `HANDOFF.md`. Look at the one-player radar at level 5 too, but do not change it.
- Done when: the notes file says whether the lines can be seen and help.

**CC14. Days between rounds: merge and look** (the building is done on the cloud side)
- Samuel wants as much as possible done in the cloud (Dec 23, 6:05 PM), so this is no longer yours to build. Pictures, sky, words and the server part are on `cloud/two-player-wip`. "The days" in `docs/CUTSCENES.md` has how it is wired and how to play one film by hand.
- **Merge** `origin/cloud/two-player-wip`. It has your `60341b9` in it, and the scenes are joined to your break, so nothing should clash.
- **Look, in Studio**, with one and two players:
  1. Win a day, lose a day. Night, the card with READY, morning, "DAY 2", and nobody waits twice. Your two-crew test too: its break comes a few seconds later now, after the night.
  2. Every picture once, by hand (27). Is the camera inside a wall, is anything too dark, does anything stay behind afterwards?
  3. Skip as one of two: only yours goes. Skip as both: the game moves on.
  4. The sky at 7, 12, 17 and 19 o'clock through the garage door and from the roof, and the frame rate while it moves.
  5. "DAY 2 · HELD 1/4" fits its box on a phone.
- The three "EON takes another piece" scenes from CC11 are News3 to News5 here, so do not build them again.
- Done when: a whole game reads as days and the notes have a line for each of the five.

**CC15 to CC20 are written in the cloud** (Samuel, Dec 23: "I want as much as possible done in duet to keep Claude code running fast."). All of it is on `cloud/bigger-base`. What is left for Claude Code is one task:

**CC15. Walk the bigger base** (approved by Samuel, "Build it". After the work you have now)
- Merge `cloud/bigger-base` and set `Config.BiggerBase = true`. Off, nothing changes.
- Walk it in Studio, in this order, and fix what looks or feels wrong:
  1. Down the pole from the roof and from the hall, up the main stairs, down the back stairs, through all four rooms. Step off the pole in the hall by steering for the table.
  2. Each of the ten consoles: its alarm, its prompt, its mini game. FUSES may be in reach from the stairs' foot, POWER from the water room and FOOD from the back stairs: if a prompt shows through a wall, say so.
  3. HIGH WATER: it fills, both wheels turn, it drains, and a full one pushes you out of the door.
  4. The control room: getting off the ladder, the view of the tower, the light at night.
  5. `SkipTo = "Tower"` on Workspace starts Dead air. With one player and with two (`tests_play`).
- Look for lamps shining through floors, signs that read backwards, and the camera getting stuck on the stairs.
- Time the slide, the ladder and a run to each room. The guesses are in `Base.Doors` (`studs`).
- Then **show Samuel the grey basement**: he wants to see things as they are made. Leave the switch off in what is published until he has played it and said yes.

**CC21. The 50 models** (with or after CC15)
- Merge `cloud/models` in place of `cloud/bigger-base`: it has all of it. Without ids the blocks show, so this can go in any time.
- **Samuel said yes to uploading these 50** (Dec 23, 9:13 PM). That can be done first, on `cloud/models`, before any merge. The steps and what to look at are under "Models" in `HANDOFF.md`.
- Done when: every model is seen in Studio, the looks in the list are answered in `docs/PLAYTEST_NOTES.md`, and Samuel has pictures.

**CC6. Damage list for the newer games**
- `init.server.luau`'s `onFail` keeps its own list of shock kinds, so Manifest, Patch and Flood do normal strike damage. Decide per kind (see `KINDS` hits in `Crisis.luau`) and update the list.
- Samuel kept all eight mini games on the board (Ghost flights, Worm, DDoS, Ransomware, Spoofed, Stolen login, Zero day, Tampered food).

**CC7. The master mix, by ear** (has to be finished before the game is released)
- Samuel wants the levels right out of the box. There is no volume screen for players, and there should not be one.
- The starting levels are in `src/client/Mix.luau`. They are common practice, not something anyone has heard. Do the "Sound mix check" in `HANDOFF.md` with Samuel, who has the final say, and write the numbers that changed in `docs/PLAYTEST_NOTES.md`. For this task you may change the numbers in `Mix.LEVEL`, `Mix.DUCK` and `Mix.CAP`, and the `volume` and `loud` values in the sound files, but not the code around them.
- Do a first pass in CC1 for anything far too loud or missing, and the full pass once the sound effects for doors, cars, prying and smashing are in.
- Samuel approved the 24 newest sounds on Dec 23 **for now**, without having heard them in the game (doors, cars, prying, smashing, the alarms, the thruster car, the cutscenes and the truck in CC8). Play each one for him in Studio, by its place in the game, and write his keep or swap in the notes. The list is on the review board under New sounds.
- Done when: Samuel has heard those 24, every line of the check passes on headphones, laptop speakers and a phone, and the notes say so.

**CC8. Sound hooks in your files** (small, any time after CC1)
Our recordings now play for these, and an older sound in your file plays on top. Take the old one out:
- `src/client/TruckControls.luau`, `moveDoors`: remove the `playOnce(look.engine.thunk, ...)` when a door shuts. `Foley` plays the cab doors and the tailgate.
- `src/client/HazardHud.luau`, near line 182: remove `Sounds.play("Thunk")` on a drone's `Hits`. `Foley` plays the hit and the smash from the drone.
- `src/client/HazardHud.luau`, near line 368: `Pack.loop("Wind", nil, 0.7, 2.2)` becomes `Pack.loop("Spray", nil, 0.5, 1)`.
- `src/client/MoreHazardsHud.luau`, near line 262: the two loops (`Wind` and `Jet`) become one: `Pack.loop("Gale", e, 0.9, 1)`.
- `src/client/HazardHud.luau`, `Bang`: a fuel cell also sets `Bang`, so the garage door bangs when a cell blows. Play the bangs only while a `Shutter` is in the Hazards folder.
- `src/client/TruckControls.luau`, `newEngine`: the engine is our own rocket rumble slowed down. Use a real truck in place of both `chug` and `hum`: `9112736299` (1995 Peterbilt, 46 s loop: driving, speeding up, slowing to idle). Load it as its own asset (`SoundSwap.asset(id)`, whole file, looping), keep today's rumble as the fallback if it does not load, and narrow the speed range to about 0.9 to 1.25, since the recording already has the engine's note in it. Other takes: `9112736109`, `9112736261`.
- Same file, line 424: the `hiss` when it stops becomes a real air brake, `9125348863` (3.5 s). `9125348906` is a longer take.
- Done when: each plays once, from the right place.

**CC9 to CC11: the other seven cutscenes.** Samuel kept all eight on Dec 23. The opening is step 1 of CC3. For each: read its table and "Building the pictures" in `docs/CUTSCENES.md`. The sound is written, so only build pictures. Any key skips, reduced motion means cuts only, nothing flashes more than twice a second.

**CC9. The endings** (after CC3 step 1; can run alongside CC10 and CC11)
- Shut down, Overrun, It let you win, then Trapped and Blackout.
- Files: new `Scenes/Endings.luau`, and `Story.luau` for the two empty lines. Nothing else.
- The city in Blackout is the city from the opening, so make it once, in CC3.
- To see one: set the `Scene` attribute on the round by hand, or finish a game with Workspace `SkipTo = Finale`.
- Done when: all five play to the end with picture and sound together, for a game with one player and with two.

**CC10. The rocket launch** (after CC3 step 1; can run alongside CC9 and CC11)
- The last way up: ten shots over the real countdown. Replaces the two launch shots and the liftoff shot in `Cinema`.
- Files: new `Scenes/Launch.luau`, and only the launch part of `Cinema.luau`.
- Nobody loses the time to board: riders who are not seated yet keep control until shot 3.
- Done when: the roar starts with the fire and not before, the booster shot is on the real separation, and EON's line in orbit is said once.

**CC11. The short ones on the wall** (falls: any time after CC1; stages: after CC4)
- A system falls: five 3 second pictures on the big wall screen, with a small copy in the corner. The first time each system falls in a game. The camera stays with the player.
- EON takes another piece: three 4 second pictures between rounds, at takeover stages 3, 4 and 5. After CC4, because both change what a new stage looks like.
- Files: new `WallScenes.luau`, and `MapWall.luau` only to make room on the wall.
- Done when: a fall never covers a mini game panel or a prompt, and nothing is on the wall when the next round starts.

What can run at the same time, with a worktree each:

| When | Side by side |
|---|---|
| Now | CC1 alone |
| Then | CC2, CC3, and one of CC5 or CC8 or the falls half of CC11 |
| After CC3 step 1 | CC9 and CC10 |
| After all of CC3 | CC4 |
| After CC4 | the stages half of CC11 |
| Last, before release | CC7 |

## 5. Running Claude Code sessions side by side

Each task gets its own worktree so two sessions never share files on disk:

```
cd ~/rogue
git fetch origin
git worktree add ../rogue-cc2 -b mac/main-screen origin/setup/rojo-starter
git worktree add ../rogue-cc3 -b mac/slow-opening origin/setup/rojo-starter
```

Open one Claude Code session in each folder. Merge each branch back into `setup/rojo-starter` when its task is done and played, then remove the worktree with `git worktree remove ../rogue-cc2`. CC2 and CC3 touch different files and can run together. CC4 and CC3 both touch `init.server.luau`, so CC4 waits for CC3.

## 6. Cloud's queue

Cloud works top down on `cloud/cyber-systems` and adds a `HANDOFF.md` entry for each.

**C1. Ghost flights for two** (Radar duo). Written, rules tested, on `cloud/two-player-wip`. Screens unchecked, waiting for CC5.
- One console sees the radar with echoes (the spotter) and calls targets. The other has the missile launcher with plain tags and no echoes (the gunner). The spotter's tap only marks; the gunner fires.
- Server state through `shareDuo`; the solo Radar with missiles stays as the one-player fallback. AVIATION is a system console, so the duo only starts when a second player and a free console exist.

**C2. Worm for two** (Isolate duo). Written, rules tested, on `cloud/two-player-wip`. Screens unchecked, waiting for CC5.
- The worm spreads one node every few seconds. Each console sees half the map and can only cut its own half's links, so the two call out which link to cut. Fallback: one player sees both halves at half speed.

**C3. Sound and voice that build with the takeover.** Done in round 5, kept by Samuel, waiting for ears.
- Calm and between-round music lists that darken with `Mood` (or `TakeoverStage / 6`), EON lines per stage and per system taken, a short "scar" sound when a system comes back weak, and `Scarred` set in `Crisis.luau` when a system is won back.

**C4. More two-player games** (all kept by Samuel on Dec 23), on `cloud/two-player-wip`: Override, Code lock (Decrypt), Ransomware (Backup), Pressure (Valves). Written, rules tested. Screens unchecked, waiting for CC5.

**C5. Callout buttons for players without voice**, on `cloud/two-player-wip`: a few short words beside the panel of every game for two, shown big on the partner's panel. Written and tested. Unchecked on a real screen, waiting for CC5.

**C5a. The 12 two-player faults** from the playtest notes. All fixed and tested outside Studio on Dec 23 (round 9 in `HANDOFF.md`), and checked in Studio by CC12. The thin lines in Ghost flights came after that (round 10), waiting for CC13.

**C5b. A sound for everything.** Doors, car doors, prying, smashing, tools, the rocket. Done in round 7, waiting for ears. The hooks in your files are CC8.

**C5c. Cutscene storyboards.** Samuel kept all eight on Dec 23. The sound for every shot is written (`SceneCues.luau`, `SceneSounds.luau`) and waits for ears. The pictures are CC3 and CC9 to CC11.

**C5d. The days.** Which film, its words and its sound: `src/shared/Days.luau`, `SceneCues.PICTURES`, `SceneSounds.day`. Tested, not heard or seen. Samuel kept the storyboards as drawn on Dec 23. The pictures are built too; CC14 is the look in Studio.

**C7. The base in one list.** Done: `src/shared/Base.luau`, `Places.luau` with levels, `Config.BiggerBase`, on `cloud/bigger-base`.

**C8. EON spreads out.** Done, same branch: `Crisis.luau` puts the consoles where Base says, goes for a few areas at a time by crew size (`Fronts`), keeps to two things in a room, and adds the run to each clock.

**C9. Dead air.** Done, same branch: `shared/DeadAir.luau` (rules, and the `Tower` attribute at its top), `server/DeadAir.luau`, `client/DeadAirHud.luau`, `runDeadAir` in `init.server.luau`. The bomber goes for the tower through `Drones.goFor`.

**C10. The rooms and the ways.** Done, same branch: `server/Basement.luau`, `server/Cut.luau`, `server/ControlRoom.luau`, `server/CommsTower.luau`, `client/PoleSlide.luau`, the arrows in `DutyHud.luau`, the live rooms on `MapWall.luau`, new shots in `Cinema.luau`. `tests_pure/basement.spec.luau` builds the base and walks a body through it.

**C11. What is left**: sounds for the new rooms, the final look.

**C6. Board upkeep**: add pictures and sounds for every new piece to the review board, and carry Samuel's Keep or Swap picks into the code.

## 7. Checks each side runs before pushing

- `lune run tests_pure/run`: all pass.
- `rojo build default.project.json -o /tmp/rogue.rbxl` and `rojo build test.project.json -o /tmp/test.rbxl`: both build.
- selene with plain Luau rules on changed files: 0 errors.
- Claude Code only: the playtest steps of the task, in Studio, with one and two players.
