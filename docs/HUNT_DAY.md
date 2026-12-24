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
| 0:00 | The board over the table lights up: today's word, who is on duty, three places. One easy alarm | Read the board now, or run? | Nothing yet | You know the word when the phone rings |
| 0:10 to 1:00 | Alarms, one at a time, about 8 to 10 quiet seconds between them | Rush for a quick win (two dots) or play it safe (one) | 10% of the base and a dot for each one lost | Dots light up. One place is crossed out |
| about 0:40 | The first call. Command offers to help the trace | Trust it or cut the line. The board tells you | A wrong word believed: two dots and 8% | Two dots for getting it right, either way |
| about 1:00 | FOUND IT. The road there opens and the car is in the yard | **Go now for one plug, or stay for two** | Going: a lost core. Staying: two alarms at once, bombers, a dot for every miss | One plug is safe and quick. Two save a whole drive |
| 1:00 to 2:00, if you stay | Alarms in pairs. Time for one, maybe both. A bomber to shoot from the yard | Which console first? Leave now, before it slips? | 14 to 18% each, and the notch you just won | The second plug comes in reach |
| the strike, about 1:15 | Alone, the base is left in peace. Over the trench, guards with a red line that stops before it fires, then the machine | Which plug first? Shoot, or hide behind the crates? Pull the last one, or run? | Your life there, and the core | A plug comes out: the building's lights jump, EON's lamp goes dark on every screen |
| the drive home | Drones on the car, more for each plug you took | Hop, boost, or stop and shoot | The core: 100% down to 0 on the way | It counts only at home. The base heals 10% a plug |
| after | EON hides somewhere new. New word, new people. It is angrier, and it has one trick less | The same choice, with less daylight | | The next hour is easier in the way you picked |
| dark at 8:00 | The clock is the daylight. A strike that is out may still finish | One more, or hold? | The day | |

## More players

- Two alarms can be taken at once, so EON sends more, by crew size.
- When some drive out, the rest hold the base. **Each alarm beaten at home takes one drone off the ones outside. Each one lost sends one more.** So home matters while you are away.
- One reads the board out loud while the other has the phone.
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

See the table at the end of this file, filled in from the last run.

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
- `Workspace.CommandRoom.HuntBoard`: a part, 13 x 6.5 x 0.3, over the table, its Front and Back faces for `client/HuntHud.luau` to draw on.
- The way out: `Sortie.hunt(options)`, `Sortie.endHunt()`, `Sortie.help()`, `Sortie.wake()`. The guards and the machine are in `src/server/Nest.luau`.
