# Handoff: `cloud/hideouts`, paused by Samuel (Dec 24, 2026)

Samuel, 12:03 PM: "Okay we can pause the duet work and pass it back to Claude code". So this stands as it was then. **Never run in Studio. No OK to publish. Nothing uploaded, and nothing in here needs an upload.**

## Joined in here

- `cloud/hunt-only` f9b32a0, the base of it all.
- The three missions: station is a sneak, plant is a hold, depot is a convoy (`docs/HUNT_DAY.md`).
- `cloud/eon-learns` c74bc8c, all of it (`docs/EON_LEARNS.md`).
- `cloud/plug-fights` 52c76fa, **the first version** (`docs/PLUG_FIGHTS.md`). It still says HANDS, EYES and VOICE.
- `src/shared/Nerve.luau`, new: EON gets harder for a crew that wins cleanly and careless with one that keeps losing.

## What the checks say

- Wide map: 807 pass, 0 fail.
- Old map: 803 pass and 1 failed in the last whole run. The failure was a wrong count in a new test, not in the game. That test is fixed and `hideouts` passes on the old map, but the whole suite was not run there again.
- The simulator's table is in `docs/HUNT_DAY.md`. The players in it are guesses.
- It all runs in a pretend Roblox. The convoy's physics, holding on to a plug while jumping, the sounds and the frame rate are untested.

## Half done

- **The plugs.** Samuel does not want what is in here now. 11:41 AM: "I don't like the idea of hands eye voice. Any alternatives". 11:43 AM: "Finding and getting plugs needs to be hard and different each time. Not just holding e". 11:44 AM: "Let's to with strike radar coms." The rework was started for `cloud/plug-fights`; when this was written that branch still ended at 52c76fa, so look there first.
- **The numbers for plugs** in `tools/simulate_hunt.luau` and `tools/hideout_players.luau` (`pull`, `Sim.CALLS`, `Sim.HURTS`) belong to the first version, so the balance has to be run again with the new one.
- **EON in many more places.** 11:44 AM: "Eon continues to move around the map and hide in different data centers computers etc." Meant for `cloud/eon-moves`, built on this branch. The three missions stay as the big hideouts.
- **Pictures** in Samuel's files are from before the plug fights were joined.

## Next, in this order

1. Run the whole suite on both maps, then build and open it in Studio. The play list is at the top of `HANDOFF.md`: holding on while jumping first, then the convoy.
2. Join the new plugs. They touch the missions only through `Nest.offer`, `Nest.fighting`, `nest.fury`, the hooks `onCall` and `onKnock`, and `locked` in `PlugFights.step`. In a mission: `called`, `mayPull`, `isQuiet`, `pulled` (`src/server/Mission.luau`).
3. Run `ROGUE_WIDE=1 lune run tools/simulate_hunt 1 all` (and 2, 3, 4) and tune `Nerve.luau`. To watch: new crews of three and four win 50 to 90% now, which may be too easy, and a day gets 40 seconds shorter for each step EON is up.
4. `cloud/own-look` changes `World.luau` and `Country.luau` too. In here one container moved in `Country.luau` for the convoy's road.
5. Publish only on Samuel's own yes.
