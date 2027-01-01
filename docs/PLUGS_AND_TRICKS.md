# Plug fights and EON's tricks in one

For the Mac. Branch `cloud/plugs-and-tricks`, one commit on `cloud/garage` 8da2442. This one guide is enough. What each thing does and why is in `PLUG_FIGHTS.md` and `EON_TRICKS.md` beside it. **None of it has ever run in Roblox.**

Samuel, Jan 1: "Yes, try both", to adding both sets and trying them in Studio, and "Yes, GitHub is fine". **Nothing to publish and nothing to upload.** Each of those needs a yes of its own. Start when the skins, guns and sounds of January 1 are done.

## What is in it
| | |
|---|---|
| **Three new ways to free a plug** | Breakers (add up the loads), Mirrors (turn EON's own laser into the door), Shutters (shoot the core through a slit that moves) |
| **The seven ways repaired** | no more rushing, guessing or waiting a lock out. The arms can be beaten alone at the hardest step. A crew gets more to do. Never the same way or trail twice in a row |
| **Three new ways for EON to hide** | False lights, Far mast, Lights out |
| **Two hops** | every other time it moves, it goes on once more |
| **Two new clues** | a ring on the big wall, and what stands beside it. In place of "HEARD" |

The eight models of the new locks (`assets/eonlocks`) are not uploaded. Parts of the same size stand there until they are, by themselves. No new sounds.

## 1. Put it on your newest code
```
git fetch origin cloud/plugs-and-tricks
git checkout -b mac/plugs-and-tricks
B=8da24421f85562f2481547619a650d111332dcc5; N=origin/cloud/plugs-and-tricks
git diff --binary $B $N > /tmp/plugs.patch
git apply --3way /tmp/plugs.patch
```
Don't merge the branch: it has the old garage in it. The patch is only what is new.

**Tried here:** on `cloud/jan1-all` 02e0973 it goes on without one clash. What your code has changed since version 82 nobody here has seen. Where a file clashes, yours wins, and the hook goes in by hand from the table below. They are small.

`tools/make_models.py` was the one file that clashed with January 1, because both put a name into the same line. Here `RogueEonLocks` has a line of its own, at the top of `SETS`. If it clashes all the same: keep your `SETS` and add `"RogueEonLocks": "eonlocks"`. The old patch files of the night (`rogue plug ways.patch`, `eon-tricks.patch`) are not needed any more.

## 2. The hooks
New files, they cannot clash: `shared/PlugMore`, `server/PlugMoreGear`, `client/PlugMoreFx`, `shared/Tricks`, `server/TrickSites`, `client/TrickFx`, `client/TrickWall`. The lines are those of this branch.

**Plugs**

| File | Lines | What |
|---|---|---|
| `shared/PlugWays` | all over | the repairs to the seven are in here. Take the whole file, unless you have changed it |
| `shared/PlugHide` | 60 to 176, 239, 279, 302 | the bag without repeats, traps that bite. Same: the whole file |
| `server/PlugBoxes` | 38, 750, 760 | builds the new things, and what the prompt says |
| | 660, 720, 774, 777, 800 | cover from the glare, nothing inside another box, who shoots from where, the tip of the real lock |
| | 1044, 1061, 1269 | traps: a short lock-out, two guards for a crew |
| `client/PlugFx` | 18, 60, 336, 424, 464, 583, 595 | draws and sounds them, a switch without power is dark |
| `shared/PlugNames` | 44 to 46 | three tips |

**Tricks**

| File | Lines | What |
|---|---|---|
| `server/Hunt` | 27, 48 | two `require` |
| | 195 | as they drive out, `Tricks.SAYS` in place of "somewhere in the circle" |
| | 211 | `far` for the strike: where its mast stands |
| | 240 | `TrickSites.begin`: a new game goes on from the last |
| | 480 | `TrickSites.moved` in place of `HideSites.beam` |
| | 514 | `TrickSites.step` in place of `HideSites.isSeen` |
| | 544 | `TrickSites.stop` at the end of the day |
| `server/Sortie` | 105, 2137 | `far` in the options, handed to `Catch.start` |
| `server/Catch` | 26, 69, 110, 126, 153, 197, 206 | the mast may be another place's (`mastAt`), and come down before it sends |
| `shared/Catch` | 24, 56, 62, 75 | `isFar`, and with it a hit counts while it still waits |
| `server/HideSites` | 31, 42, 564, 574 | `Made` is exported, `isDark` keeps one unlit |
| | 667, 682 | new `HideSites.of` and `again`, and `isSeen` takes a distance |
| `shared/HuntDay` | 49, 81, 109, 335, 942 to 950 | fields `clues` and `trick`, cleared when it moves |
| | 342, 408 | `read` uses the clues. New `learn` and `disguise` beside it, `hear` is gone |
| | 487 to 504, 1038, 1202, 1207 | where they are called |
| | 530 to 550, 593 | `move` may go in two hops |
| | 1295, 1299, 1568 | words for what is seen, new `HuntDay.fooled`, `clues` in the view |
| `shared/Search` | 39, 43, 49 | wider circle, `NEIGHBOURS`, 190 seconds at a big one |
| | 111, 156, 162 | `reach`, used by `next` and `flee` |
| `client/HuntHud` | 27, 29, 49, 130, 712 | `clues` from the round to the wall |
| `client/HuntWall` | 33, 35, 70, 296, 359 | `TrickWall` draws them where "HEARD" was |
| `client/init.client` | 77 | starts `TrickFx` |
| `tests_pure/hide_places.spec` | 203 | EON may cross the water when it flees |

## 3. The tests and the numbers
`lune run tests_pure/run`, and once more with `ROGUE_WIDE=1`. Here, both sets together: **small map 1,478 pass and 1 fails, wide map 1,534 pass and 3 fail.** The same ones fail on 8da2442 with nothing added: one in `garage` (standing beside the car after a swap) and, on the wide map only, two in `tower` (Ridge in the control room). Any other failure is from putting it together with your code. The two-player check passes on both.

Whole games won by **good** pretend players, in percent, the three plans (go out with one, two or three plugs ready) together, 900 games for each number, EON moving about, wide map:

| Good players | Before | Only the tricks | Only the locks | **Both** | Both, by plan |
|---|---|---|---|---|---|
| Alone | 58 | 50 | 55 | **51** | 69, 35, 49 |
| Two | 57 | 50 | 55 | **44** | 48, 52, 31 |
| Four | 56 | 35 | 45 | **26** | 33, 31, 15 |
| Eight | 8 | 1 | 2 | **0** | 0, 0, 0 |

Used to it: alone 2 and now 4, two 11 and now 6, four 6 and now 1, eight 0 and 0. New players won no game before and win none now. A few points either way are chance.

Measured with `NET=1 RUNS=600 PUSH=1 ROGUE_WIDE=1 ROGUE_PULLS=<file> lune run tools/simulate_hunt <crew> games`, the file from `lune run tools/simulate_plugs table <crew> <file>`. "Before" is 8da2442 in the same tool. The players are a guess: read the numbers for the shape. **Nothing was rebalanced.** Crews of four and eight are hit hardest. Whether that is too much is for Samuel to say, after a try.

## 4. Look at it in Studio
Attributes on Workspace, before EON is found:

| | |
|---|---|
| `PlugWay` | `Breakers`, `Mirrors`, `Shutters`, or one of the seven: `Bolts`, `Tow`, `Crossfire`, `Liar`, `Arms`, `Light`, `Battery` |
| `PlugLevel` | 1 to 5, how hard the lock is |
| `HuntTrick` | `Double` (false lights), `FarMast`, `Dark` (lights out), `Plain` |
| `HuntPlace` | `TOWN HALL`, or any other small place. Then `HuntTrace` = 4 finds it |
| `HuntHop` and `HuntMove` | both true: it moves in two hops, now |

**The locks**
1. **Breakers:** up to three prompts are 1.7 studs apart. Does the one somebody looks at get the key? Can the loads be read, on a phone too?
2. **Mirrors:** is it clear which way a mirror sends the beam before it fires? If not, make `PlugMore.DARK` longer. Is the whine of 0.9 seconds (`CHARGE`) enough to get away?
3. **Shutters:** can somebody follow the slit on foot and hit the core? Is a round stopped by anything on the way (the plates have CanQuery off)?
4. **Light:** after a switch the others go dark until the light has gone by. Does that read as no power?
5. Two people at once on each of them. The sounds, by ear: all of them were there already.

**The tricks**

6. **False lights:** can the smoke be told from the road, about 100 studs off? That is the whole clue.
7. **Far mast:** is the red line thick enough from 300 studs (`beam.Width0` in `TrickSites`)? The mast can be shot or rammed before anybody is at the machine.
8. **Lights out:** is the crackle too loud right at the door (`LOUD` in `TrickFx`)? It is the static of the base's own radios.
9. **The wall:** the ring, and the line of words under the trace. Too much to read?

**Both at once**

10. `Dark` with `Mirrors`, and `Double` with `Light`: do the red lights of the place drown those of the lock, or the other way round?
11. `FarMast` with `Mirrors`: two red lines. Does anybody mix them up?
12. One whole day with nothing set, alone and with two: does it feel fair, and is it as hard as the numbers below say? Frame rate at a small place with a lock open.

Nothing on the screen says what to do, and it should stay so. If something is too hard to see, make the thing itself clearer, not a text. **Don't change how hard it is:** the numbers go to Samuel first.

