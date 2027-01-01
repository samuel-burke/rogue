# The ways to free a plug

EON's three plugs (STRIKE, RADAR, COMMS) hang in boxes. Which box it is, a trail says (`src/shared/PlugHide.luau`). How it opens is one of ten ways, out of a bag, so none comes twice before all have been, and never the same one twice in a row where another one fits.

Nothing is held down. No text says what to do: command says what is odd about it, once a game.

## The ten

| Way | What EON does | What gets you in | Room | Quiet |
|---|---|---|---|---|
| Bolts | Lights them up one after another | Shoot them in that order | 5 | |
| Tow | Has the door shut for good | Hook, rope, car, a hard pull | 14, a car | |
| Crossfire | Plates that only its own guns get through | Let one aim at you, and step aside | 10, sky | |
| Liar | Says which cable to cut. Every word is a lie | The live one is only lit while it talks | 6 | yes |
| Arms | Two arms that strike | Shoot them as they do. Both have to hang at once | 11 | |
| Light | A light that goes over every switch | One switch at a time, behind its back | 9 | yes |
| Battery | No power, and most batteries are flat | Read the gauges, carry the full ones over | 7 | yes |
| **Breakers** (new) | A lock that takes exactly one load | Add up what is painted on the breakers until the meter stands on the red line. One amp more and all of them trip | 5 | yes |
| **Mirrors** (new) | Its own laser, in pulses, through the yard | The mirrors turn only in the dark. Send the next pulse into the door. It burns whoever stands in its way | 9 | yes |
| **Shutters** (new) | A core on the roof behind shutters that swing | It is open where their slits meet, seen from where you stand. Rounds on the steel come back, and it looks out of its own slit | 6 | |

The new three are in files of their own: `shared/PlugMore.luau` (rules and numbers), `server/PlugMoreGear.luau` (builds them), `client/PlugMoreFx.luau` (moves them), `assets/eonlocks` (eight models, one atlas, not uploaded: parts stand there until then). Where Mirrors find no room among walls and other boxes, the box gets Breakers.

## What was wrong with the seven (Jan 1)

Pretend players played each of them to the end for the first time (`tools/plug_players.luau`).

| | Before | Now |
|---|---|---|
| Arms, hardest step, alone | Could not be won by somebody new: no time to step aside | The high arm looks away sooner. 95% |
| Arms, in a crew | Three seconds: the same arms for one and for twelve | They take more from more people |
| Light, in a crew | Everybody stood at a switch and pressed: under a second | Power comes back to the switches only after the light has gone over them, and it goes over one that is left |
| Liar | Cut them all, two seconds, 20 to 40 hurt | A wrong one bites (22), starts all over on other lines, and calls |
| Battery | Try them all: one to three seconds | More of them, more to carry, and a flat one keeps the slot shut for a moment |
| All of them | Stand by for 100 seconds and the lock burns out | That counts only while somebody is at it. Else 300 seconds, and it sends for guards every 20 |
| Traps | Guessing cost 12 and was quicker than looking | 20, three seconds in which no box opens, and from level 2 on EON moves the plugs |
| The bag | The last one could be the first of the next round | Not any more, for trails as well |
| Crews over three | Got the same lock as three | All ask for more from a crew |

Seconds for a plug, all ways together, from the easiest step to the hardest (`simulate_plugs table`):

| | Before | Now |
|---|---|---|
| New, alone | 6 to 27 | 9 to 33 |
| Used to it, alone | 5 to 12 | 6 to 19 |
| Good, alone | 4 to 9 | 6 to 15 |
| Good, three of them | 4 to 9 | 5 to 13 |

A strike is about 5 seconds longer by it. What that does to whole games, alone and together with EON's tricks: `docs/PLUGS_AND_TRICKS.md`.

Good players who press and shoot everything as fast as they can, alone, at level 3: Bolts let in 20% of them, Liar 21%, Breakers none, Mirrors 29%, Shutters 1%. Light and Battery still let most in, at a price (21 and 33 hurt).

In a small place half of the boxes have little room before them (6 studs). There it was Bolts or Liar every time. Now it is one of four. `tools/count_plugs.luau` counts that, place by place.

## To look at it

- `lune run tools/simulate_plugs [way ...] [cheat]`, `ROGUE_WIDE=1 lune run tools/count_plugs 1` (slow)
- Pictures: `python3 tools/make_models.py --pretend /tmp/models`, then `ROGUE_MODELS=/tmp/models lune run tools/preview/plugs /tmp/p.json Mirrors` and `tools/preview/rooms.py`
- In Studio, on Workspace: `PlugWay` = the name of one, `PlugTrail`, `PlugLevel` = 1 to 5

## Only Studio can say

1. **Breakers:** up to three prompts stand 1.7 studs apart. Does the one you look at get the key?
2. **Breakers:** can the loads be read from where you stand, on a phone as well?
3. **Mirrors:** is it clear which way a mirror sends the beam before it fires? If not, make `PlugMore.DARK` longer.
4. **Mirrors:** the whine before a pulse is 0.9 seconds (`CHARGE`). Enough to get out of the way?
5. **Shutters:** can the slit be followed on foot? `SWINGS` and `SLIT`.
6. **Light:** the switches go dark while they have no power. Does anybody see why?
7. By ear: every sound is one that was there already.
