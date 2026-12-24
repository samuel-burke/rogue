# The hunting day

Samuel, Dec 23: "It does not feel fun at all." Then, to the plan of hunting EON instead of waiting for it: "Yes, build one day."

This is one rough day to find out if it is fun. It sits beside the normal game and changes nothing in it. The rules are in `src/shared/HuntDay.luau`, with every number to tune at the top.

## The day in one breath

EON runs from a machine hidden at one of three places. Every alarm you beat traces it. Once you know where it is you choose: go now and pull one plug, or stay under fire until you can pull two or three. Then you drive out, shoot your way in, pull the plugs and carry the core home. Pull all three before dark.

EON's three plugs are three things it can do. You pick which goes first.

| Plug | While it is in | Once it is out |
|---|---|---|
| HANDS | Hits two consoles at once | One at a time, and a step easier |
| EYES | Bombers over the yard, one more guard | No bombers, one guard less |
| VOICE | Sounds like command on the phone | Every call is true |

## Minute by minute, alone

A player who knows the consoles. Times are from the simulator, not from play.

| When | What happens | What you decide | What you can lose | What winning changes |
|---|---|---|---|---|
| 0:00 | The big wall lights up: a map of the country with three places, today's word and who is on duty. One easy alarm | Read the wall now, or run? | Nothing yet | You know the word when the phone rings |
| 0:10 to 1:00 | Alarms, one at a time, about 10 quiet seconds between them | Rush for a quick win (two dots) or play it safe (one) | 13% of the base and a dot for each one lost | Dots light up. One place is crossed out |
| second or third quiet moment | The first call. Command offers to help the trace | Trust it or cut the line. The wall tells you | A wrong word believed: two dots and 8% | Two dots for getting it right, either way |
| about 1:00 | FOUND IT. The road there opens and the car is in the yard | **Go now for one plug, or stay for two** | Going: a lost core. Staying: two alarms at once, bombers, a dot for every miss | One plug is safe and quick. Two save a whole drive |
| 1:00 to 2:00, if you stay | Alarms in pairs. Time for one, maybe both. A bomber to shoot from the yard | Which console first? Leave now, before it slips? | 15 to 22% each, and the notch you just won | The second plug comes in reach |
| the strike, about 1:15 | Alone, the base is left in peace. Over the trench, guards with a red line that stops before it fires, then the machine | Which plug first? Shoot, or hide behind the crates? Pull the last one, or run? | Your life there, and the core | A plug comes out: the building's lights jump, EON's lamp goes dark on every screen |
| the drive home | Drones on the car, more for each plug you took | Hop, boost, or stop and shoot | The core: 100% down to 0 on the way | It counts only at home. The base heals 10% a plug |
| after | EON hides somewhere new. New word, new people. It is angrier, and it has one trick less | The same choice, with less daylight | | The next hour is easier in the way you picked |
| dark at 8:00 | The clock is the daylight. A strike that is out may still finish | One more, or hold? | The day | |

## More players

- Two alarms can be taken at once, so EON sends more, by crew size.
- When some drive out, the rest hold the base. **Each alarm beaten at home takes one drone off the ones outside. Each one lost sends one more.** So home matters while you are away.
- One reads the wall out loud while the other has the phone.
- More guards, and more drones on the car.

## Against the four points

| A game is fun when | Where it is here | What was cut because it failed |
|---|---|---|
| You choose | Go or stay. Which plug. Which console first. Trust or cut | A menu to start a strike: getting in the car is the choice |
| You get better | Six consoles, always the same game at the same place. Quick wins count double. EON steps up when you beat two quickly in a row, and down when one gets through | Fourteen shuffled games. A clock that made fast players wait |
| Winning changes something | Dots, a crossed out place, a plug that takes one of its tricks away | Credits for an alarm |
| Pressure comes and goes | Waves with a breath after each. A calm drive out, a loud one home | Alarms on a fixed timer. Case, errands, duties, siege, flood, cell: all off on this day |

## The six games

POWER breakers, WATER valves, SILOS launch cables, AVIATION ghost flights, RELAY firewall, FUSES worm. Shorter than in the normal game, five steps of hard. Three are hands on machines and three are real security work: block the intrusion, spot the spoofed flight, cut the worm off.

## What the simulator says

`lune run tools/simulate_hunt` (or with a crew size) plays 800 days for each kind of player. The players are guesses, so read it for the shape.

The last run is at the end of this file. What it shows:

- **A day runs about 4 to 8 minutes.** The first strike leaves after about one minute if you go for one plug, four if you wait for three.
- **Early is safest and slowest, two is the middle, three is fastest and risky.** Somebody new who waits for three wins 23% of days, against 56% for one.
- **For the best players waiting nearly always pays.** They win almost every day either way and are faster. If real players get that good, raise `DAMAGE` for three notches, or shorten the breath there.
- **Four new players who wait lose nearly always** (0 to 15%). If that is so in play, lower the number of alarms for a big crew.

## For whoever builds on this: who sets what

All on `ReplicatedStorage.Round`. JSON unless it says otherwise, and `""` when there is none.

| Name | Set by | What |
|---|---|---|
| `Hunt` | Hunt.luau | `HuntDay.view`: `{ stage, trace, most, ready, place?, out, plugs, pulled }`. `""` outside a hunting day, so it is also the switch |
| `HuntBoard` | Hunt.luau | `{ word, names, shift }` |
| `HuntOrder` | Hunt.luau | `{ id, name, word, place?, endsAt, seconds }`. Never says whether it is a lie |
| `HuntSay` | Hunt.luau | `{ n, text, tone }`, tone is Good, Bad or Plain. One line of news. `n` goes up |
| `HuntEnd` | Hunt.luau | `{ isWin, grade, left, seconds, base, stats, best? }` once the day is over |
| `Sortie` | Sortie.luau | as before, and for a strike also `hunt = true`, `guards`, `allowed`, `pulled`. `part` says which place |
| `Crises` | Crisis.luau | as before. Items of a hunting day have `hunt = true` and `quickAt`, the server time up to which beating it is quick |
| `State`, `Phase`, `EndsAt`, `Integrity` (plain) | Hunt.luau | `Assault`, 1 to 4 (one more than the notches), when it gets dark, the base |

- Remote `HuntAnswer` on the round, from a client: `(id: number, isTrusted: boolean)`.
- What there is to read is on the map wall: `client/HuntWall.luau` draws a page over it (`MapWall.huntPage`), from `shared/HuntMap.luau`, which takes the country from `shared/MapPlan.luau`. The part `HuntBoard` is gone. The round's attribute of that name is still where the word and the names are.
- During a hunt a low table stands in for the one with a screen, which would hide the wall (`server/HuntTable.luau`).
- The way out: `Sortie.hunt(options)`, `Sortie.endHunt()`, `Sortie.help()`, `Sortie.wake()`. The guards and the machine are in `src/server/Nest.luau`.

## The last run

800 days for each line. "Goes at" is how many plugs the player waits for. "Lost" is alarms, "S A B" the share of days with that grade.

Alone:

```
player      goes at    win  length  won in   base  plugs   lost  calls strikes   first
new         1          56%    467s    451s     98   2.49    0.0    2.3     3.0     88s  S0 A0 B56
new         2          58%    455s    431s     81   2.27    1.5    2.7     2.0    215s  S0 A0 B57
new         3          23%    471s    435s     39   1.71    3.5    2.9     1.5    305s  S0 A1 B22
used to it  1          97%    377s    373s    100   2.96    0.0    1.7     3.2     57s  S0 A36 B60
used to it  2          92%    356s    344s     98   2.88    0.5    1.9     2.2    131s  S8 A42 B40
used to it  3          83%    350s    322s     79   2.70    2.1    2.2     1.3    223s  S11 A42 B29
good        1         100%    305s    305s    100   3.00    0.0    1.3     3.1     39s  S15 A70 B14
good        2         100%    268s    268s    100   3.00    0.1    1.3     2.1     90s  S64 A23 B10
good        3          99%    232s    229s    100   2.98    0.3    1.3     1.1    141s  S84 A7 B7
```

Two players:

```
player      goes at    win  length  won in   base  plugs   lost  calls strikes   first
new         1          62%    468s    454s     74   2.59    2.6    2.0     3.1     70s  S0 A0 B62
new         2          62%    424s    398s     43   2.41    4.5    2.2     2.1    150s  S0 A5 B57
new         3          10%    358s    394s      8   0.85    5.3    2.3     1.4    221s  S0 A1 B7
used to it  1          98%    368s    365s     99   2.98    0.1    1.4     3.3     48s  S0 A46 B51
used to it  2          98%    309s    306s     99   2.98    0.2    1.4     2.2     90s  S24 A52 B21
used to it  3          87%    280s    254s     72   2.78    2.4    1.7     1.3    147s  S49 A27 B10
good        1         100%    294s    294s    100   3.00    0.0    0.5     3.1     33s  S23 A65 B10
good        2         100%    240s    240s    100   3.00    0.0    0.7     2.1     64s  S88 A5 B6
good        3         100%    196s    196s     99   3.00    0.4    0.9     1.1    104s  S90 A1 B7
```

Four players:

```
player      goes at    win  length  won in   base  plugs   lost  calls strikes   first
new         1          55%    462s    442s     39   2.51    5.6    1.0     3.2     59s  S0 A0 B54
new         2          15%    317s    351s      6   1.33    6.8    0.8     1.7    115s  S0 A0 B14
new         3           0%    248s    474s      0   0.19    5.9    1.3     1.0    177s  S0 A0 B0
used to it  1          98%    364s    361s     99   2.98    0.2    0.3     3.3     40s  S0 A54 B43
used to it  2          98%    303s    300s     98   2.98    0.5    0.3     2.2     72s  S25 A55 B17
used to it  3          68%    240s    226s     46   2.13    3.5    0.6     1.2    107s  S52 A11 B3
good        1         100%    275s    274s    100   3.00    0.0    0.0     2.9     26s  S32 A58 B9
good        2         100%    236s    236s    100   3.00    0.0    0.1     2.1     52s  S89 A3 B7
good        3         100%    180s    179s    100   2.99    0.2    0.1     1.1     76s  S91 A3 B5
```

## Sound

Music goes by player, not by round (`src/client/HuntMusic.luau`): out of the yard it is Drive until the car is past the trench, Strike at the place, Escape once the core moves. At the base it is Rise1, Rise4 from two plugs on, Doom when the base is low or 40 seconds are left, and Hero for 40 seconds after a core is home. All tracks were in the game before. The set that is likely next loads ahead.

Effects read the round's attributes (`src/client/HuntSound.luau`). `HuntSay.cue` is one of True, Caught, Fooled, Refused, Dead, Trace, CoreHome, CoreLost, Won, Gone, Dark. A line without a cue has the sound of its tone.

## Added on the Mac after the first Studio run (Dec 23, 2026, not published)

- **The win:** `Round.Dawn` = true for 10 seconds before the card. The building jolts, two seconds of dark, the sky goes round to 7 in the morning in 6 seconds, and the Hero music. The clock goes away.
- **Home at speed:** a core on the car counts when it goes past the front door faster than 60, not only when it stops.
- **The core** is offered from 4.5 studs (was 7), so nobody takes it by mistake in front of the last plug. Lifting it still ends the pulling.
