# How EON hides, and what gives it away

Built in the night of Jan 1, 2027, on `cloud/garage` 8da2442. Samuel, Dec 24: "Eon continues to move around the map and hide in different data centers computers etc." Jan 1, "And 1?" to making every hunt play differently. Never run in Roblox Studio. Nothing uploaded, no new sounds or models.

## What was wrong

`tools/simulate_hunt` played every day without EON moving, so its win rates were of a game nobody plays. With `NET=1` it now moves, and a pretend crew has to look for it on the real roads (`tools/search_players.luau`). That showed:

- **The same job again.** Four trips in five were one small place, one mast, one plug. The three missions came up on one trip in twenty each, because EON left a big place after 95 seconds.
- **Nothing to work out.** On most trips the circle was all there was to go by, and it alone gave the place away: crews drove to a wrong one on one trip in four or less.
- **To and fro.** Chased over the river or the canal, EON went from CROSSING to FERRY and back to CROSSING. SLUICE and FREIGHT had one place to go to.

## What is new

**Three ways to hide at a small place, each in turn with the plain one:**

| | What a crew sees | What gives it away | What it costs to get wrong |
|---|---|---|---|
| **False lights** (`Double`) | Red windows and a red lamp at two places | Only the real one has smoke, and light under its shutter. And only one fits the clues | Up to two more guards, and the false one goes dark |
| **Far mast** (`FarMast`) | A thin red line from one roof to a mast at another place | The line: smoke at one end, the mast at the other | At the machine first, it sends itself out over there. Drive, or have somebody there |
| **Lights out** (`Dark`) | Nothing. Every radio crackles and the headlights shake | Louder the nearer it is | Time. At its door all the lights come on at once, and it starts to run |

**A new move.** Every other time EON moves in two hops: the red line goes to one place and a few seconds later on to the next. Command does not say which way. Somebody has to be looking, or they wait for the next clue.

**Two new clues beside the sound.** The echo is how far from the base it is, a ring on the big wall across the circle. The witness is what stands beside it: a clock, a boat, a fan as tall as a house. The first notch always gives one. A call judged right or a quick win gives another. They are always true, and all three with the circle leave one place (tested: more than 97 times in 100). The wall does the working out only on the first day, and only for a crew that has not won before.

**And the fixes.** EON waits 190 seconds at a big place (95 before). The circle stays wider. Chased, it may cross the water when there is only one place on its own side. It always has four places to go on to. A new game begins with the places, tricks and clues the last one did not have.

No line on the screen says what to do. Command states one fact as they drive out.

## The numbers

`NET=1 PUSH=1 ROGUE_WIDE=1 lune run tools/simulate_hunt <crew> repeats` and `... games`. Pretend players, so read them for the shape.

| Alone, before and after | New | Used to it | Good |
|---|---|---|---|
| Finding and doing all the same as the hunt before | 26 to 1% | 7 to 0% | 5 to 0% |
| Different ways of finding and doing, in ten hunts | 5.1 to 9.1 | 7.2 to 9.9 | 8.2 to 10 |
| Same missions in the same order as the hunt before | 32 to 21% | 18 to 10% | 15 to 2% |
| Only the circle to go by | 84 to 30% | 70 to 24% | 60 to 25% |
| Trips to a small place | 80 to 60% | 79 to 65% | 80 to 63% |
| Same first place as the hunt before | 3 to 3% | 4 to 3% | 5 to 2% |
| Different first places, in ten hunts | 7.4 to 7.1 | 7.3 to 7.4 | 7.3 to 7.7 |

Whole games won by good players, the three plans together: alone 59 to 50%, two 64 to 55%, four 60 to 40%, eight 11 to 1%. Used to it: 3 to 3, 13 to 6, 9 to 4, 0 to 0. New players win none before or after. Nothing was softened. **Eight good players hardly ever win now.** They were close to that before, and `Search.STAYS_BIG` is the first number to try if that is too few.

What the numbers cannot say: whether people see the smoke, hear the crackle or look up at the line. That needs Studio.

All 13 small places were driven to, found and won on the real strike server, alone and with three. The three big ones have their own tests (`hideouts.spec.luau`), which pass.

## Try one in Studio

On Workspace, before EON is found: `HuntTrick` = `Double`, `FarMast`, `Dark` or `Plain`, `HuntPlace` = `TOWN HALL` (or any small place), then `HuntTrace` = 4. `HuntHop` = true and `HuntMove` = true shows the two hops. `HuntPlace` only works before it is found.

Look at:
1. False lights: can the smoke be told from the road, about 100 studs off? That is the whole clue.
2. Far mast: is the red line thick enough from 300 studs (`beam.Width0` in `TrickSites.luau`)? The mast can be shot or rammed before anybody is at the machine.
3. Lights out: is the crackle too loud right at the door (`LOUD` in `TrickFx.luau`)? It is the static of the base's own radios.
4. The wall: the ring and the line of words under the trace.

## Files

New: `src/shared/Tricks.luau` (the rules and every number), `src/server/TrickSites.luau` (what is seen), `src/client/TrickFx.luau` (the radio and the headlights), `src/client/TrickWall.luau` (the wall), `tests_pure/tricks.spec.luau`, `tools/search_players.luau`, `tools/preview/tricks.luau`.

## Hooks in files that were there

The line numbers are after the change, from 8da2442.

| File | Lines | What |
|---|---|---|
| `src/server/Hunt.luau` | 27, 48 | two `require` |
| | 195 | as they drive out, `Tricks.SAYS` in place of "somewhere in the circle" |
| | 211 | `far` for the strike: where its mast stands |
| | 240 | `TrickSites.begin`: a new game goes on from the last |
| | 480 | `TrickSites.moved` in place of `HideSites.beam` |
| | 514 | `TrickSites.step` in place of `HideSites.isSeen` |
| | 544 | `TrickSites.stop` at the end of the day |
| `src/server/Sortie.luau` | 105, 2137 | `far` in the options, handed to `Catch.start` |
| `src/server/Catch.luau` | 26, 69, 110, 126, 153, 197, 206 | the mast may be another place's (`mastAt`), and come down before it sends |
| `src/shared/Catch.luau` | 24, 56, 62, 75 | `isFar`, and with it a hit counts while it still waits |
| `src/server/HideSites.luau` | 31, 42, 564, 574 | `Made` is exported, `isDark` keeps one unlit |
| | 667, 682 | new `HideSites.of` and `again`, and `isSeen` takes a distance |
| `src/shared/HuntDay.luau` | 49, 81, 109, 335, 942 to 950 | fields `clues` and `trick`, cleared when it moves |
| | 342, 408 | `read` uses the clues. New `learn` and `disguise` beside it, `hear` is gone |
| | 487 to 504, 1038, 1202, 1207 | where they are called |
| | 530 to 550, 593 | `move` may go in two hops |
| | 1295, 1299, 1568 | words for what is seen, new `HuntDay.fooled`, `clues` in the view |
| `src/shared/Search.luau` | 39, 43, 49 | wider circle, `NEIGHBOURS`, 190 seconds at a big one |
| | 111, 156, 162 | `reach`, used by `next` and `flee` |
| `src/client/HuntHud.luau` | 27, 29, 49, 130, 712 | `clues` from the round to the wall |
| `src/client/HuntWall.luau` | 33, 35, 70, 296, 359 | `TrickWall` draws them where "HEARD" was |
| `src/client/init.client.luau` | 77 | starts `TrickFx` |
| `tests_pure/hide_places.spec.luau` | 203 | EON may cross the water when it flees |

If your copy has changed one of these since 8da2442, the hooks are small enough to put in by hand from the patch.

To add a way to hide: a name in `Tricks.NAMES`, a case in `Tricks.hide` and `Tricks.SAYS`, and one in `show` of `TrickSites.luau`. Leave `KEY + 1` to `KEY + 9` in `been` for them.
