# The fight for each plug

**This describes `52c76fa`. The code after it is different and unfinished: see `PLUG_REWORK_HANDOFF.md`.**

Samuel, Dec 24: "But are they too easy to take?" Then, to three changes that would make each trip different: "Do all three". This is the first of them. Branch `cloud/plug-fights`, from `cloud/hunt-only` f9b32a0.

Before, a plug was a button held for 1.2 seconds. Now EON fights for it, each plug in its own way. **Never run in Studio. Nothing new was uploaded: no meshes, pictures or sounds.**

## How each one plays

| Plug | What EON does | What you do | What a friend does |
|---|---|---|---|
| HANDS | The arm on the floor sweeps round low. The one over the rack comes down on your head | Jump the low one, step aside from the high one. Both work with your hand still on the plug | Four bullets in an arm's hub and it hangs limp for 3.5 seconds |
| EYES | Its light goes over the ground. Now and then it goes dark, then looks straight at whoever is pulling | Keep out of it. At the very edge you can still hold on | Four bullets in the eye blind it for 3 seconds. Then it looks for whoever did that, and not at the plug |
| VOICE | It talks through one cable of four and tells you which to cut | Every word is a lie. The live cable is only lit while it talks. Cut it, and it jumps to another. Cut that too | One reads the lamps, the other cuts. And somebody has to shoot what it calls in |

- **Letting go is allowed.** What is loose stays loose for 2.5 seconds, then slips back 3% a second.
- **With a friend within 34 studs it goes 1.3 times as fast, with two on the same plug 1.7 times.**
- **Each plug out on the same trip makes the next fight a level harder**, and from day 3 all of them start one higher. Four levels: quicker arms, a faster light that turns back half way, lamps that flicker to fool you.
- A fight begins only with no guards in the air. Guards that it calls do not stop it. Alone there are never more than two.
- A blow shakes every hand off for 0.7 seconds. Low arm 14, high arm 22, a wrong cable 16, out of 100.
- Walk off for 3 seconds and it folds up. What you did comes undone slowly.

On the screen there is only the usual ring on the button, and what EON says as one line under the picture. The plug itself comes out of its socket as you work. The marker hides for whoever is in the fight and says COVER THE PLUG to the others. Command explains each fight in one line until that plug has been won once.

## How long it takes, by the simulator

`lune run tools/simulate_plugs` plays them with pretend players. Seconds alone, the first plug and the third on one trip:

| | HANDS | EYES | VOICE |
|---|---|---|---|
| New | 12, 13 | 16, 20 | 17, 25 |
| Used to it | 10, 11 | 9, 9 | 10, 12 |
| Good | 9, 9 | 7, 7 | 8, 9 |

A day has 30 seconds more of light for it (`HuntDay.SECONDS`, 480 to 510).

## Where it is

| File | What |
|---|---|
| `src/shared/PlugRules.luau` | All of the rules, and every number at the top |
| `src/shared/PlugPose.luau` | How the two arms stand |
| `src/server/PlugFights.luau` | Builds the arms, the light and the cables, runs the rules, turns the prompts on and off |
| `src/client/PlugFx.luau` | Moves the arms and the light, the lamps, the sounds, the line EON says |
| `src/server/Nest.luau` | Has one `PlugFights` for its machine |
| `tests_pure/plugs.spec.luau`, `support/puller.luau` | 29 checks, and somebody who wins a fight, for other tests |
| `tools/simulate_plugs.luau`, `tools/preview/plugs.luau` | Pretend players, and the pictures |

Small changes elsewhere: `Sortie.luau` (`mayPull` no longer looks at the guards, `fury` in the options, `fight` in what it shares, the remote says `Knock`), `Hunt.luau` (`fury`), `HuntDay.luau` (daylight), `NestRules.luau` (`words`, `boxes`), `SortieHud.luau`, `Foley.luau` (nine entries, all recordings that were there).

## For another kind of hideout

Same machine, another place: use `Nest.build` as now and there is nothing to do.

- `Nest.offer(nest, isOn, isQuiet)` every frame, before `Nest.step`: whether one more plug may come out. It took the place of `Nest.setPrompts`. `isQuiet` lets a fight begin with guards about.
- `Nest.fighting(nest)` is the plug being fought for, or nil.
- `nest.fury` = 0 or more makes every fight that many levels harder. `Sortie.hunt` takes it as `fury`, read once somebody has left.
- `hooks.onPull` is called when a fight is won. Answer with `Nest.pull`.

Another machine: `PlugFights.build({ model, at, plugs, eye, hooks })` and `PlugFights.step(fights, dt, people, may)` every frame. `plugs` are `{ body, prompt, isOut }` by name, any one to three of HANDS, EYES and VOICE. Give the model the tag `Nest`, or no screen draws it.

- **One that moves:** `at()` is where it is now, and everything is judged in its own space. Move the whole model with it, the part `FightFrame` too: the client hangs the arms, the light and the plugs on that. VOICE needs its cable posts 15 studs in front (`PlugRules.CABLES`), so on a convoy use it only when it has stopped.
- **One held against waves:** guards do not stop a fight that has begun. To let one begin under fire, pass `start = true` in `may`.
- **Room it needs:** 9.5 studs to the right as you face away from the racks, 16 in front. `NestRules.boxes` has all of it for the tests.

**Joining `cloud/hideouts` (looked at e15cbcb).** A trial merge clashes in Sortie, SortieHud, HuntDay, simulate_hunt, hunt_sortie.spec and HANDOFF. Nest merges by itself.

- `mayPull`: keep `mission.mayPull` and drop the guards from it. In `stepHunt`: `Nest.offer(hunt.nest, mayPull(current, hunt), mission ~= nil and mission.isQuiet())` before `Nest.step`. `mayTake` stays as it is there.
- `takePlug`: 28 studs, not 20. The cables are out in front.
- Daylight: 540 there already has more than the 510 here. Keep 540.
- `s.pull` in the tests is `support/puller.luau` now, also in `support/strike.luau`.
- `simulate_hunt`: the fights are `pull` by level in place of 2.5 seconds a plug.
- To settle by playing: does being seen by the EYES light end a sneak? It calls guards. And has the convoy room for the cables where it stops?

## To try in Studio

`HuntTrace` = 12 on Workspace, then drive out. `PlugLevel` = 1 to 4 makes every fight that hard.

1. **Holding on while jumping and stepping.** Does Roblox keep the prompt held through a jump, and 4 studs to the side? The whole of HANDS leans on it. If not, raise `PlugRules.REACH`.
2. **The low arm:** can the jump be timed by eye? Too early or late: `SWEEP`, and the slack of 0.09 in `stepArm`.
3. **The high arm:** the dark spot gets its amber edge when it no longer follows you. Is that seen in daylight?
4. **The light:** can its edge be read on the ground, by day and at dusk? `EyePool` and `EyeBeam` in `PlugFx.luau`.
5. **The voice:** speech only works in a published place. In Studio there is only the line of text.
6. **Blows:** 32 studs a second backwards and a red flash. Does anybody land in a wall?
7. **Two players:** one pulls, one covers. Is covering fun?
8. By ear: every sound here is an old recording at another speed. Nobody has heard them.
