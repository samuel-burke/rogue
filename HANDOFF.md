# Handoff: cloud/cyber-systems

Built on Dec 23, 2026 by a cloud Claude session while the Mac session was out of usage.
Branched from `origin/setup/rojo-starter` at `991eacf` ("Work in progress: new crew models and store art script").
Nothing here has been run in Roblox Studio. Everything below still needs a playtest.

Samuel asked for work the Mac was not doing, so this branch leaves the truck, the duty system, HazardHud, CrisisHud's logic, the crew faces and the round and loss flow alone.

## Start here

- **Working in parallel:** `docs/PARALLEL_PLAN.md` has who owns which files, the branches, the shared contracts and both work queues. `docs/CLAUDE_CODE_START.md` has the prompt to paste into the first Claude Code session.
- **Review board:** Samuel's private page with pictures, sounds and Keep or Swap: https://claude.ai/artifact/C8J7KwiEP5Hooi9ShkvH4B (its source is in the channel's files under rogue-review-board).

## Round 5 (Dec 23, afternoon ET): the takeover you can hear

Samuel said the game flips from clear to red and back to clear, when he wants a takeover that builds. This is the sound half of that. The lights and the healing are CC4 in the plan.

- **One number:** `src/shared/Mood.luau` turns `Mood` (or `TakeoverStage / 6` until CC4 sets it) into everything below. It has three tiers (0, 0.3, 0.6) and some slack, so a small win never drops it back a tier. Only a new game clears it.
- **Quiet between rounds:** the music goes Calm, then `Uneasy`, then `Dread` (new lists in `Soundtrack.luau`). With no `Mood` set that is stages 0 to 1, 2 to 3 and 4 to 6. Case music turns to Dread in the last tier too.
- **Under everything:** new `src/client/Dread.luau`. A low machine drone rises from nothing and stays through assaults and wins, and the building groans more often as it grows. It is silent in `Silence` and after a loss. `Dread.ENABLED = false` turns it off.
- **Each new stage:** the music drops out for a second, a string sting hits, and EON says the stage line that is on the screen.
- **Assaults:** late in the takeover Doom comes in with 1 system lost instead of 2, and below up to 60% base instead of 40%. Hero after a comeback gets shorter, 35 s down to 20 s. A win still gets Hero.
- **EON's voice:** gets lower (4 to 6 semitones down), slower, rougher, drier and louder over the suit radio. Numbers are in `Mood.voice`; `PITCH_BY_EAR` and `SPEED_BY_EAR` in `EonVoice.luau` shift the whole range.
- **EON's lines:** `src/shared/EonLines.luau`. New lines for each system taken, a system won back, an assault starting and the quiet between rounds, in three tiers from polite to openly cruel.
- **Scars (a rule change):** a system won back, or still held when a round ends, is weak for 150 s, up to 300 s at the end of the takeover. Its strikes have 85% of the usual time. `Crisis.luau` sets `Scarred`. The console keeps a faint crackle, a short electrical flicker plays when it comes back, and an amber note says STILL WEAK, LESS TIME THERE. Samuel chose to keep the lost time (Dec 23), so tune `SCAR_CLOCK` in the playtest but do not remove it.
- **Tests:** `tests_pure/support/roblox.luau` is a small pretend Roblox, so the real sound modules and the real `Crisis.luau` can run under Lune. `takeover_sound.spec.luau` plays six rounds through them.
- Checks: lune 126 passed, 0 failed; both rojo builds; selene 0 errors. **Nothing has been heard.** The new tracks' `loud` values and all new volumes are guesses.

Playtest these (Studio, then a published place for the voice):
1. Set `TakeoverStage` on `ReplicatedStorage.Round` to 1, 2, 3, 4, 5, 6 in turn, during Quiet. Each step: a second of silence, the sting, then darker. Uneasy starts at 2 and Dread at 4. A track change should cross-fade and never cut.
2. At stage 6, is the drone felt and not annoying after five minutes? Tune `BED_GAIN` and `GROAN_VOLUME` in `Dread.luau`.
3. At stage 5, win a round: Hero should still feel like relief over the drone. Then lose one: total silence at the black screen.
4. In a published place, hear EON at stage 1 and stage 6 back to back. If 6 sounds like a cartoon, raise `PITCH_BY_EAR` to 1.
5. Lose a system, win it back: power-up, flicker, faint crackle, the amber note, and less time on the next strike there.

## On this branch only (`cloud/two-player-wip`): two-player Ghost flights and Worm

Do not merge this into `setup/rojo-starter` until CC5 is done. **Both screens are unchecked: nobody has looked at how they are laid out.** The rules, the server side and the fallbacks for one player are tested (157 passed with everything above, both rojo builds, selene 0 errors).

- **Ghost flights for two** (`RadarTwo`, at AVIATION): the spotter sees which planes are ghosts and holds a lock on one. The gunner sees plain tags and fires. A missile only hits what is still locked when it arrives, so they have to talk.
- **Worm for two** (`IsolateTwo`): each player has half of the network and can only cut their own half. Both cuts have to be in the same numbered gap.
- **With one player:** the launcher fires by itself for a lone spotter, a lone gunner is shown the ghosts now and then, and a lone Worm player can cut both halves while the worm goes at half speed.
- Files: `src/shared/Cyber/RadarDuo.luau`, `IsolateDuo.luau` (rules), `src/client/MiniGames/RadarTwo.luau`, `IsolateTwo.luau` (screens), `Crisis.luau`. Shared edit in `CrisisHud.luau`: two names in DUOS and one DUMPS line, `RadarTwo`, the same as `Radar`'s.
- The rules modules load a neighbour with `require("./Name")`. Check that this works in your Studio version.

Check in Studio, with two players in `test.project.json` and then with one:
1. Workspace `Strike = RadarTwo`, then `IsolateTwo`. Look at both sides of each at phone size (520 x 270) before anything else: is anything cut off, overlapping or too small to tap?
2. Can two people who have never seen it work out who does what from the goal line?
3. One player leaves half way: the game carries on for the other.
4. Mouse, touch and gamepad on both sides.

## Round 4 (Dec 23, about 11 AM ET)

- **Ghost flights:** picking a tag fires an interceptor from the middle of the scope. A ghost goes up in a burst; a real plane gets ABORT: CIVILIAN halfway and costs time. New library sounds: Launch and Splash (`SoundSwap.luau`), with the pack's Hiss and Bolt standing in until they load.
- **SPOOFED (new, kind `Swipe`):** one card at a time, an email or a connection with 2 or 3 big facts. Swipe left to block, right to trust, or tap BLOCK / TRUST, or LB / RB on a gamepad. It replaces Phishing and Fake certificate in `SOLO` (their files stay, unused). Registered in `Crisis.luau` KINDS and SOLO and in CrisisHud's GAMES list (one more name).
- **Stolen login, simpler:** 3 to 5 accounts, each a row of big icons on a day clock. Tap the account and LOCK. Tips at levels 1 and 2.
- **Zero day, simpler:** 1 or 2 warning cards and 3 to 6 big tiles. Tap every tile a card hits. From level 3, outside tiles under attack go first, and one look-alike tile is safe. Goal line: "Patch every tile the cards warn about".
- **Countdown:** the last 5 seconds play a deep thump each second, not a click (`Soundtrack.COUNTDOWN`).
- Checks: lune 108 passed, 0 failed; both rojo builds; selene 0 errors on changed files.

Playtest these:
1. `Strike = Radar` at AVIATION: tap a ghost, see the missile fly and the burst; tap a real plane, see ABORT and lose time. Several missiles can be in the air at once.
2. `Strike = Swipe`: drag cards both ways on touch, use the buttons, and LB / RB on a gamepad. Check that a rotated card clips at the panel's edge.
3. `Strike = Logs` and `Strike = Patch` at levels 1, 3 and 5: the icons read on a phone, and the time feels fair.
4. `tests/cyber_check.luau` still covers Phish and Certs; add Swipe when convenient.

## What changed

### 1. Nine new cyber defense mini games

Each is a client panel in `src/client/MiniGames/` plus a pure puzzle module in `src/shared/Cyber/` (no `game` in it, so it can be tested outside Studio).

| Kind | Title | Real technique | Where |
|---|---|---|---|
| Manifest | TAMPERED FOOD | Supply chain integrity: check shipment fingerprints against the signed depot ledger, quarantine the ones that do not match | FOOD system game |
| Radar | GHOST FLIGHTS | ADS-B spoofing: drop the flights that primary radar cannot see, or that jump impossibly | AVIATION system game |
| Phish | PHISHING | Email header checks: look-alike domains, SPF/DKIM fail, hidden link, odd reply-to | solo strike |
| Logs | STOLEN LOGIN | Sign-in log hunt: impossible travel, failed burst then success, new device at night then admin | solo strike |
| Isolate | WORM | Network segmentation: cut links so the worm cannot reach the critical node, within the min-cut budget | solo strike |
| Patch | ZERO DAY | Vulnerability management: patch only what the advisories hit, exposed and exploited first, real version compare | solo strike |
| Certs | FAKE CERTIFICATE | TLS certificate checks: wrong host, bad dates, untrusted issuer, pinned fingerprint | solo strike, drones |
| Backup | RANSOMWARE | Backup recovery: high entropy marks encrypted snapshots; restore the newest clean one that passes its checksum | solo strike, blackout |
| Flood | DDOS | Traffic filtering: block in-step bot bursts, keep ragged real users, hold the load under the line | solo strike, shock |

All support mouse, touch and gamepad, and scale over levels 1 to 5. From level 3, Certs, Backup and Flood each have an EON trick (a fake certificate where only the pinned fingerprint is wrong, a VERIFIED CLEAN stamp on the first infected backup, and a flood that moves to new address blocks once cut while one real source is as loud as a bot). Names, domains and advisories are made up.

### 2. FOOD and AVIATION are systems now

Behind `Config.FiveSystems = true` (set it to false for exactly the old three-system game).

- **FOOD:** give it up with SHORT RATIONS (for 20 s every mini game mistake costs 3x time). While EON holds it, each lost strike takes 8 more off the base.
- **AVIATION:** give it up with GROUND ALL FLIGHTS (for 20 s the next target is hidden: no amber glow, NEXT ???, no duty call-outs). While EON holds it, drones come every 24 s.
- **Loss rule:** `Config.SystemsToLose = 3`. The assault is lost when EON holds any three systems, the same count as before.
- New client module `src/client/SystemEffects.luau` shows the short notes for these at the bottom of the screen.
- PhaseHud shows five system icons when the switch is on.

### 3. Sound and music

Samuel said there is no real background soundtrack and the alerts sound like a fast-food ordering system. The cause was found and fixed in code:

- The own synth UI sounds were bright tuned beeps (Good was a two-note "order ready" ding, Clear a C-major jingle, Alert a pager beep, Strike a cutlery crash). They are now swapped for Roblox library sounds (switches, relays, klaxons, deep booms, power-downs). All of it is in `src/client/SoundSwap.luau`, with `SoundSwap.ENABLED` to turn it off. If a library sound has not loaded yet, the old pack sound plays, so nothing goes silent.
- Music was very quiet (about -25 to -18 dBFS). The levels are now 1.6x louder.
- Assault phase 1 used the same tracks as the calm case music. It now has its own tense tracks.
- Tracks now loop and cross-fade about 12 s before they end, so there is no silence between tracks.
- The music was hushed before every strike. It is now hushed at most once every 12 s.
- In a case's last minute the music was ducked to 0. It now ducks to 0.35 under the Score.

### 4. Music that follows the fight, and EON's deep voice

Samuel asked for a "saving the world" or "the world is ending" soundtrack with no ticking clock, and a deep male voice for EON.

- The three clock tracks are gone from Rise1. It now has three trailer tracks (Attack Formation END, Ultimate Travesty, Blindsided).
- Two new lists in `Soundtrack.luau`: **Hero** (the team winning) and **Doom** (EON winning). During an assault `mood()` picks them: Doom when EON holds 2 or more systems or the base is under 40% (it lifts at 45%); Hero for 35 s after a system is won back while EON holds at most one, and in the closing stretch (40 s left or the last wave) when EON holds none and the base is at 60% or more. Otherwise the phase lists play as before. A mood list stays at least 25 s. After any win, Hero comes in 6 s later instead of Calm. `Soundtrack.MOOD_MUSIC = false` turns all of this off.
- New `src/client/EonVoice.luau` speaks every EON line through Roblox's AudioTextToSpeech: the round's EonLine when a case's hunt starts, the short lines in `Sounds.luau`, the satellite taunt, and EON's lines in the story scenes. Voice "1" (British male), 4 semitones down, speed 0.88, with a low double, an EQ, a little distortion and chorus, and a concrete room reverb. It comes out of the ceiling speaker and faintly over the suit radio, one line at a time, and dips the music while it speaks. `EonVoice.ENABLED = false` turns the voice off. Before this, `Sounds.luau` spoke with voice "2", a British female voice, which is why it did not sound deep.
- `init.client.luau` has one more line at the end: `require(script.EonVoice).start(room, round)`.

## Files

New:
- `src/client/MiniGames/Manifest.luau`, `Radar.luau`, `Phish.luau`, `Logs.luau`, `Isolate.luau`, `Patch.luau`
- `src/shared/Cyber/ManifestPuzzle.luau`, `RadarPuzzle.luau`, `PhishPuzzle.luau`, `LogsPuzzle.luau`, `IsolatePuzzle.luau`, `PatchPuzzle.luau`
- `src/client/SystemEffects.luau`, `src/client/SoundSwap.luau`, `src/client/EonVoice.luau`
- `tests/cyber_check.luau` (Studio check), `tests_pure/` (Lune tests and runner)
- `HANDOFF.md`

Changed:
- `src/server/Crisis.luau`: new KINDS, SOLO, FOOD and AVIATION systems, Ration and Grounded, `showTarget()`, loss at `LOSE_AT`
- `src/shared/Config.luau`: `FiveSystems`, `SystemsToLose`
- `src/client/CrisisHud.luau`: **3 lines only** (see below)
- `src/client/init.client.luau`: one line at the end, `require(script.SystemEffects).start(round)`
- `src/client/PhaseHud.luau`, `src/client/Compromise.luau`: five system icons and screens
- `src/client/Pack.luau`, `Sounds.luau`, `Soundtrack.luau`, `WorldSounds.luau`: sound swap hooks and music fixes
- `tests_play/TwoPlayerServer.server.luau`: the giving-up check covers Manifest and Radar, plus "grounded hides the next target"

## Merging with the Mac's work

The Mac was mid-merge of the truck and duty branches, touching `init.server.luau`, `HazardHud.luau`, `CrisisHud.luau`, `Duty.luau`, `DutyHud.luau` and `README.md`. This branch does not touch any of them except `CrisisHud.luau`, where only these lines changed:

1. Line 22, the GAMES list now ends with `"Manifest", "Radar", "Phish", "Logs", "Isolate", "Patch"`.
2. Two lines added to DUMPS after the Lockout line:
   - `Manifest = { text = "SHORT RATIONS", price = "mistakes cost triple", color = Color3.fromRGB(110, 235, 150) },`
   - `Radar = { text = "GROUND ALL FLIGHTS", price = "no next target", color = Color3.fromRGB(190, 150, 255) },`

Suggested order:
1. Finish the truck and duty merge on the Mac and commit it.
2. `git fetch origin && git merge origin/cloud/cyber-systems`.
3. If CrisisHud conflicts, keep the Mac's version and re-add the three lines above.
4. Run the checks and the playtest below.

README was left alone because of the merge. After merging, add FOOD and AVIATION to its systems table, add the six new kinds to the `Strike` list, and add `SoundSwap.ENABLED` / `Config.FiveSystems` to the testing shortcuts.

## Checks that were run here

- `rojo build default.project.json` and `rojo build test.project.json`: both build.
- `lune run tests_pure/run`: 95 passed, 0 failed. These check that each puzzle is the same for the same seed, solvable and fair at every level over hundreds of seeds, plus the min-cut maths against brute force and version compare edge cases. To run them: `cargo install lune --locked` (or `rokit add lune`), then `lune run tests_pure/run` from the repo folder.
- selene (plain Luau rules, config kept outside the repo): 0 errors on every new or changed file.
- **Not run:** luau-analyze strict type checking, anything in Studio.

## Playtest list

### Mini games
For each of `Phish`, `Logs`, `Isolate`, `Patch`, `Manifest`, `Radar`, `Certs`, `Backup`, `Flood`, set Workspace `Strike` to the name and check:
1. The panel opens with its game and goal line.
2. It reads on a phone layout (520 x 270 area) and with a gamepad.
3. Winning gives STOPPED. A wrong move slips and costs time. Letting it run out does its hit: Phish, Isolate, Radar and Certs bring drones, Logs and Backup a blackout, Patch, Manifest and Flood a shock.
4. Try `StrikeLevel` 1 and 5 and judge the time: a calm player should take about 15 to 25 s at level 3. Radar may be on the quick side.

### FOOD and AVIATION
1. `Strike = Manifest` at FOOD: hold SHORT RATIONS. A 20 s countdown note shows, and mistakes in other games cost 6 s instead of 2.
2. `Strike = Radar` at AVIATION: dump it. You should see NEXT ???, no amber console, no duty call-outs, and a "FLIGHTS GROUNDED" countdown. The target returns after 20 s.
3. Let Manifest run out: the F icon gets a red cross, the FOOD screens show static, and each later lost strike costs about 8 more.
4. Let Radar run out: drones come about every 24 s while EON holds AVIATION.
5. Lose any 3 of 5 systems in one assault: the round is lost. With 2 it carries on.
6. Set `Config.FiveSystems = false`: three icons, no dump at FOOD or AVIATION, the old game.
7. Two-player test (test.project.json): "giving up" passes for all five, plus "grounded hides the next target".
8. In Studio: `require(game.ServerScriptService.Tests.cyber_check)()` returns 9 lines with no errors.

### Sound (listen with phone-sized speakers too)
1. Wait about 30 s after start for the library sounds to load (players named `Swap<id>` under SoundService.RoguePack).
2. Screen buttons: a soft metal toggle, never a beep.
3. `SkipTo = Assault`: tense music from the start, clearly louder than before, and it never goes silent between tracks.
4. `Strike = Breakers`:
   - Opening: a submarine klaxon.
   - Taps: metal toggles.
   - A wrong move: a siren blat or buzzer.
   - Winning: a big metal switch, then a power-up sweetener.
5. Let a strike run out: a deep reverberant boom with a quiet metal crash. This is the health hit Samuel disliked.
6. A system taken: a power-down with a sub boom, then the owned console crackles. Won back: a servo powering up.
7. Phases 3 and 4: eerie low drones instead of shrill whines.
8. Case last minute: the music stays audible under the Score.
9. Set `SoundSwap.ENABLED = false`: the old sounds come back. The music changes stay.
10. Swap any sound that misses: every id and its volume is in `SoundSwap.luau` and `Soundtrack.luau`, with the store name beside it.

### Mood music and EON's voice (needs a published place for the voice)
1. `SkipTo = Assault`. Win a system back (let one fall, then beat it at its console): Hero should cross-fade in within about a second, and stay at least 25 s.
2. Let two systems fall, or the base drop under 40%: Doom comes in (after any Hero has had its 25 s). It should not flip back and forth.
3. Win an assault: 6 s after the win sound, Hero plays. Set `Soundtrack.MOOD_MUSIC = false`: Calm again, and only the phase lists in an assault.
4. Listen to the three new Rise1 tracks in phase 1. Their `loud` is a guess: if they jump out, raise `loud` toward 0.17.
5. In a published test server: EON's lines are spoken in a deep male voice, never two at once, with the music dipping a little. Try `VOICE_ID` "3" and "5", and `PITCH_BY_EAR` and `SPEED_BY_EAR` a step either way. If it sounds too buzzy, lower `edge` in `Mood.voice`; too muddy, lower `SUB_LEVEL` or `LOW_GAIN`.
6. In an unpublished Studio place the voice fails quietly and the lines stay text only. The output should show no errors from EonVoice.

## Audio assets used

All of these were looked up on the Roblox Creator Store (create.roblox.com/store/audio) on Dec 23, 2026. The sound effects are uploaded by @ProSoundEffects ("Courtesy of Pro Sound Effects"), one of Roblox's licensed audio partners, free to use in any experience. The music sits in the same Roblox library id range as the APM tracks the game already plays, listed under library labels. I did not open every music page to confirm the uploader, so check the creator line in Studio's Toolbox before publishing.

| Slot | Id | Store name | Plays |
|---|---|---|---|
| Tap | 9120094547, 9120093264, 9120102194 | Toggle Switch Metal Industrial Equipment 14, 12, 10 | console and mini game taps, screen buttons |
| Tick | 9118138693, 9118138684 | Relay Clicks 15, 14 | mini games (and the countdown if COUNTDOWN = "Tick") |
| Good | 9119727134 | Switch Impact On Flip Up Large Metal 2 | right move, game won |
| Bad | 9119159511, 9113085665 | Siren Blat 2, Alarm Buzzer 3 | wrong move |
| Alert | 9119662934 | Submarine Alarm Klaxon 6 | new alarm |
| Klaxon | 9119662649, 9118805665 | Submarine Alarm Klaxon 3, Sci Fi Alarm Buzzy Whining Klaxon 2 | new hazard, Lockout |
| Strike | 9125484526, 9125484367, 9125404340 | Deep Hits Big Reverberant Booms Rumbling Tail 1 and 2, Boom Impact Deep Distant Thumping Hits | strike lands, hazard announce |
| Count | 9125404340 | Boom Impact Deep Distant Thumping Hits (same file) | each of the last 5 seconds of a timed phase |
| Strike layer | 9116546593, 9116546326, 9116547037 | Metal Crash 4, 2, 7 | under the boom |
| Phase | 9125484743, 9125484709 | Deep Hits Big Reverberant Booms (other takes) | phase cards, defeat |
| Taken | 9117873165 + 9119661511 | Power Down 6 + Sub Boom Slapback Element 1 | a system falls |
| Freed | 9114583503, 9117882503 | Giant Servo Motor Powering Up 2, Power Up Accelerating Motors 1 | a system won back |
| Clear | 9117888197 | Power Up Sweeteners 12 | alarm or hazard cleared |
| Stall | 9113432516 | Bicycle Tire Impact Metal Dumpster 13 | an address blocked at the table |
| Static loop | 9117070077 | Neon Zaps Broken Intermittent Lights 2 | owned console, live cable |
| Hum3 loop | 9114353539 | Evil Drone Eerie 2 | assault phase 3 |
| Hum4 loop | 9114353374 | Evil Drone Deep Unsettling Rumbly Keening 3 | assault phase 4 |
| FOOD bed | 9114036693 | Deep Synthetic Drone 3 | FOOD console |
| AVIATION bed | 9114036717 | Deep Synthetic Drone 2 | AVIATION console |
| WrongBlock | 9113086633 | Alarm Buzzer 4 | wrong block in a case |
| LightsOut, Low sting | 9117872810 | Power Down 2 | case alert, integrity under 25% |
| Music Rise1 | 9044580204, 1837824826, 9042039434 | Attack Formation (END) (Epic Score), Ultimate Travesty (A) (Epic Score), Blindsided (Kosinus) | assault phase 1 |
| Music Hero | 1837823897, 9044581775, 9042040174, 1839459610 | You Were Born for This (A) (Aaron Sapp), Attack Formation (A) (Epic Score), Gates Of Freedom (Kosinus), Grand Overture (Kosinus) | the team winning, after a win |
| Music Doom | 9044584201, 9044714920, 1841554557, 9042040296 | Evil Overlord (A) (Epic Score), Massive Destruction (Kosinus), Dark Empire (KPM Main), Largely Outnumbered (Kosinus) | EON winning |
| Music Rise3 | 9044846256 | Escape Recursion (a edit 1) (KPM Trailers) | assault phase 3 |
| Sting Fear | 1835330595 | Bad Puncture Building Stabs (Aardvark), first 5 s | strike landed, defeat |
| Sting Big | 1839571500 | Sudden Impact (Kosinus), first 4 s | assault start, phases |
| Sting Hazard | 9039981895 | Hellish (Bruton TV Series) | new hazard |
| Music Uneasy | 9043585893, 9043586295 | Night Search (b), The Missing (c) (KPM Main Series, Laura Rossi Dark Drama) | quiet between rounds, middle of the takeover |
| Music Dread | 9043585865, 9043585698 | The Monster in You (b), Guilty (b) (same album) | quiet between rounds and cases, late in the takeover |
| Sting Stage | 9043590051 | The Monster in You (sting) (same album) | a new takeover stage |
| Takeover drone | 9118069484 | Reactor Start Low Pitch Throbbing Drone 4 | under everything, louder each stage |
| Building groans | 9116553418 | Metal Creaks Interior Warehouse 1 | now and then, more often late |
| Scar | 9117070077 | Neon Zaps Broken Intermittent Lights 2 (first 2.2 s) | a system comes back weak |

The Laura Rossi album was opened page by page on Dec 23: uploaded by @APMOfficial, and its page says it was recorded at Abbey Road Studios.

Other verified ids that are not used yet but may be handy: 9113073796 and 9113073742 (Air Raid Siren Old Fashioned 2 and 1, 30 s), 9125709757 (Neutral Zone Alarm High Low Choral Tones, 14 s), 9120985853 (Zaps Sharp Attack 1), 9125446911 (Computer Room Power Up And Down Whirring Buzz, 19 s), 1835354876 (Time To Die Clock, Aardvark), 1837115697 (Brooding Sky, Bibliotheque).

## Review board

Samuel has a private review page with pictures of each new mini game, every music and sound pick with a "Listen on Roblox" link, and Keep or Swap beside each: https://claude.ai/artifact/C8J7KwiEP5Hooi9ShkvH4B
The pictures were drawn by running the real panel code in a stand-in Roblox under Lune, so fonts and spacing are close but not exact. Check his picks there before tuning sounds.

## Not verified

- Nothing has been heard. Every volume and every `loud` value for the new tracks is a first guess, marked "tune by ear" or "unmeasured" in the code.
- The Klaxon 3 cut at 2.6 s and the sting parts were placed blind, so a sting may click at its end.
- About 37 extra audio loads finish around 30 s after start. Roblox may throttle some. The old sounds play until they are ready.
- Mini game layout, fonts (Radar and Manifest use RobotoMono), RichText strike-through in Patch, the radar sweep rotation, and gamepad selection order.
- Strict types: the code was read for strict-mode errors but luau-analyze was not available.
- Balance: half of the 10 consoles are now systems and EON prefers systems 55% of the time, so expect more Manifest and Radar strikes and systems lost more often. Tune in `Crisis.luau` (`aim`) if it feels too hard.
- `init.server.luau`'s onFail has its own list of shock kinds, so Manifest and Patch do normal strike damage. Change that there after the Mac merge if they should hit harder.
- The last 5 seconds of a timed phase now play a deep distant thump each second (`Soundtrack.COUNTDOWN = "Thump"`), not the relay click, since Samuel does not want a ticking clock. "Tick" brings the click back, "Off" leaves those seconds to the music. Still check by ear whether the Pulse heartbeat or the case Score read as a clock.
- The FrontDoor EON recording may not match the new deep TTS voice.
- Flood's MAX label now sits above its line, and Backup's restore button says RESTORE NOW for the newest snapshot, like its column. Both checked only in the preview pictures.
- Music: recorded library tracks only (APM and Pro Sound Effects on the Creator Store). None of it was written for this game, so the Mission Impossible style theme Samuel wants would need a composer. A voice actor would be the movie-quality answer for EON.
