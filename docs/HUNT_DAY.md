# The hunting day

Samuel, Dec 23: "It does not feel fun at all." Then, to the plan of hunting EON instead of waiting for it: "Yes, build one day."

It began as one rough day beside the normal game. Then, Dec 24, after playing it: "The hunt version is already feeling better. We can just remove the old game and the whole new game is hunt version." So now a game is a run of these days. The rules are in `src/shared/HuntDay.luau` (a day), `LastNight.luau` and `Campaign.luau` (a game), with every number to tune at the top of each.

## A whole game

Three days won: the rocket has fuel, guidance and keys, and the last night begins. Two lost: EON has the base. So a game is two to four days, 17 to 34 minutes. The first day is always the plain hunt. The other three kinds come once each, shuffled.

| Day | What is different | Why it plays differently |
|---|---|---|
| THE HUNT (`First`) | Nothing. The day below | It teaches the rules |
| DEAD AIR (`Silence`) | The line is cut. Nothing is traced until two people have mended it from two places. More of the calls are lies | It starts away from the consoles, and the wall matters more |
| IT KEEPS MOVING (`Runner`) | Found, it stays 70 seconds and a bit, then packs up. Two dots are left of the trail | Holding out has an end |
| IT COMES TO YOU (`Siege`) | The garage door, a flood, a fuel cell, a live cable, the fan, the eye, the walkers. No bombers, unless AVIATION is lost | The trouble is in the building, not only at consoles |

**From day to day:** systems EON still holds (each costs 8% of the base in the morning, and 0.09% a second until it is taken back), how worn the base is, the rocket's parts, a reward after each win, and how far EON's takeover is. Systems won back stay weak until a new game.

**From day 2 on:** FOOD joins the consoles, one alarm in a while takes two people at two places, and a spy shows up. **From day 3:** COOLANT.

**EON reads the crew:** three alarms beaten quickly in a row and the clocks get shorter, up to a quarter. Lose some and they get longer, up to half, and the next alarms are a level easier.

**EON learns the trip** (`docs/EON_LEARNS.md`): the road they take, how many plugs they wait for and which they pull first. What works once it is ready for the next time.

## The world (`WorldWar.luau`, `WarMap.luau`)

The computer on the command table and the big wall show how far EON has the world: blue is free, amber contested, red EON's. The hunt's own page on the wall has no room for it. Nothing is chosen by chance, so every screen shows the same.

| What | On the map |
|---|---|
| The day goes on | EON goes to one neighbour after another, 7 regions in a day. It begins with 6 of 27 |
| A day won, or lost | It keeps 1 of those 7, or 8 |
| A plug pulled | It loses 1.5 for the rest of the day |
| An alarm | The system's part of the world is contested. A line goes from a city EON has to the base, and is there when the clock is out |
| A system lost | Its part is EON's until it is taken back: POWER Europe, WATER Africa, FOOD the Americas, AVIATION the Pacific, SILOS Asia |
| The missiles count down | Both screens show only that, with the ways to ten cities. On the last night too |

## The last night

One copy of EON is left, in one of five satellites. The state is `Launch`, then `Satellite`, then maybe `Switch`.

1. **Count, 90 seconds.** The rocket leaves with whoever sits in it. Every alarm beaten at home rules a satellite out, two at the most before the ship is up.
2. **Climb.** Nothing hits the base while everybody watches.
3. **Orbit, 48 seconds.** The ship's screen shuts one satellite off. Guess now, or wait for home to rule out one more. One wrong guess costs 12 seconds, a second one ends it.
4. **Switch, 28 seconds, 40 for somebody alone.** If it gets away, or nobody was aboard: three seconds on the main switch in the server room turns off everything, everywhere.

| How it went | Ending |
|---|---|
| The copy is shut off, and somebody carries the blank drive | TRAPPED |
| The copy is shut off | SHUT DOWN |
| The main switch | BLACKOUT |
| It got away | IT LET YOU WIN, which counts as lost |
| The base fell, or two days were lost | OVERRUN, or THE LAST WAR if two or more of EON's calls were believed |

### The walkers at the rocket (`PadRules.luau`, `PadWalkers.luau`)

Whoever flies has to get past them. One beat, in the count only. The climb, the orbit and the switch stay as they were.

| When, on the count | What happens |
|---|---|
| 0:08 | The first comes out of the dark, 120 studs west of the rocket. The next ones 3 seconds apart, east and west in turn. Alone one, two people two, three or four people three, from five on four |
| 0:17 | One line: "Something is walking out to the rocket." Nothing else is said and nothing is on the screen |
| about 0:25 | They stand at the legs of the launch mount and pry. That is for the eye and the ear: it does nothing to the rocket or the base |
| somebody on the field | They leave the mount and come for them, at 13 studs a second (people run at 24). Both arms go up, three quarters of a second later they come down: 22 of a hundred |
| 1:10 | Twenty seconds before it leaves. They go back to the mount and hit nobody any more |
| 1:30 | The engines light and they fall under them. Quiet, as before |

- **They keep somebody off a field, not off the lift.** The field is 62 studs around the rocket. Within 22 studs of the lift's button they never come, and it can be pressed from 14.
- **Ways past:** run and do not stop, draw them to one side, let somebody else draw them, shoot them from the edge of the field (they do not leave it, and have no gun), or drive through one. One that is down stays down.
- **They block nothing:** nobody bumps into them. An alarm still waits while the only one there is out by the rocket.
- They are a pack of `Raid.luau`, which got one thing for it: `pack.after`, called for each after its step.

In Studio: `HuntNight = true` on Workspace before Play. It is read when a game begins, which then starts with the last night. `HuntSkip = "Copy"` ends it.

## The day in one breath

EON runs from a machine hidden at one of three places. Every alarm you beat traces it. Once you know where it is you choose: go now and pull one plug, or stay under fire until you can pull two or three. Then you drive out, shoot your way in, pull the plugs and carry the core home. Pull all three before dark.

Each plug is a fight of its own: `docs/PLUG_FIGHTS.md`.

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
| 0:00 | The big wall lights up: a map of the country and who is on duty. Command says why EON is here. One easy alarm, which is the first dot of the trace | Look at the code book now, or run? | Nothing yet | You know your way around the page when the phone rings |
| 0:10 to 1:00 | Alarms, one at a time, about 10 quiet seconds between them | Rush for a quick win (two dots) or play it safe (one) | 13% of the base and a dot for each one lost | Dots light up. One place is crossed out |
| second or third quiet moment | The first call. Command offers to help the trace | Trust it or cut the line. The code book on the table has the word for that line and that hour, the wall has the names | A wrong word believed: two dots and 8% | Two dots for getting it right, either way |
| about 1:00 | FOUND IT. The road there opens and the car is in the yard | **Go now for one plug, or stay for two** | Going: a lost core. Staying: two alarms at once, bombers, a dot for every miss | One plug is safe and quick. Two save a whole drive |
| 1:00 to 2:00, if you stay | Alarms in pairs. Time for one, maybe both. A bomber to shoot from the yard | Which console first? Leave now, before it slips? | 15 to 22% each, and the notch you just won | The second plug comes in reach |
| the strike, about 1:15 | Alone, the base is left in peace. Over the trench, guards with a red line that stops before it fires, then the machine | Which plug first? Shoot, or hide behind the crates? Pull the last one, or run? | Your life there, and the core | A plug comes out: the building's lights jump, EON's lamp goes dark on every screen |
| the drive home | Drones on the car, more for each plug you took | Hop, boost, or stop and shoot | The core: 100% down to 0 on the way | It counts only at home. The base heals 10% a plug |
| after | EON hides somewhere new. A new page in the code book, new people. It is angrier, and it has one trick less | The same choice, with less daylight | | The next hour is easier in the way you picked |
| dark at 8:30 | The clock is the daylight. A strike that is out may still finish | One more, or hold? | The day | |

## More players

- Two alarms can be taken at once, so EON sends more, by crew size.
- When some drive out, the rest hold the base. **Each alarm beaten at home takes one drone off the ones outside. Each one lost sends one more.** So home matters while you are away.
- One reads the wall out loud while the other has the phone.
- More guards, and more drones on the car.

## Three hideouts, three missions

Samuel, Dec 24: "Is this just too easy and repeatable to win the day that way?" Then "Do all three" to: EON fights for each plug, EON learns, and each hideout plays differently. This is the third. On the wide map only. The rules and numbers are at the top of each part of `src/shared/Hideouts.luau`.

EON never hides at the same place twice in a row, and has been to all three before one comes back, from day to day as well.

| Place | Mission | How it goes | What going wrong costs |
|---|---|---|---|
| **STATION** | **Sneak** (`Sneak.luau`) | Three search lamps go round, and the guards sleep. Keep behind the walls and every plug comes out without a shot. The road round is quiet, the jump is heard. A lamp can be shot out, but a shot is heard as well | A second and a half in the light, three shots or a car at full speed: everything wakes, with one more guard. Then it is the fight it was |
| **PLANT** | **Hold** (`HoldOut.luau`) | A blast screen stands before the plugs. Throw the breaker, then stay in the yard, 18 seconds for each plug, while waves come. Every other wave, one drone sits on the breaker and nothing moves until it is shot. The screen drops, pull any one plug, it comes up again | Leaving the yard loses time. Going down: it is shut again |
| **DEPOT** | **Convoy** (`Convoy.luau`) | The machine is in a trailer that runs as soon as somebody is over the river, with a truck before it that sends drones and one behind that drops charges. Ram its wheels, or shoot them from the other seat: two alone and three together on the first day, one more later. It rolls to one of two stands, its side falls open, and there is the machine | After 72 seconds (84 alone, and 4 less with each level) it drives off over the hills. The trail is still warm: two dots |

- **All three work alone.** The driver has no gun, so ramming is enough by itself. It fills the boost, too.
- **All three end the same:** pull what may be pulled, take the core, drive it home. Never seen at the station: nothing follows the car for nine more seconds.
- **More guards** (`HuntDay.guards`) means larger waves at the plant and more drones from the convoy. Each one shot on the chase is one less at the machine.
- **The day is a minute longer** (540 seconds, 630 for somebody alone), because a strike takes 80 to 120 seconds now.
- **One marker, as before.** Its words come from `Hideouts.words`. Nothing new is on the screen.
- **IT KEEPS MOVING** is still a day of its own: there the machine packs up at any place if nobody comes. A convoy runs once somebody has.

**With the other two changes**

- **The plugs:** at the station the machine is half asleep until the alarm, so its fights are a level easier, and when it calls for guards nobody comes, but it is heard. At the plant the yard stands still while a plug is being fought for. In the convoy it all begins at the stand.
- **What EON has learned:** a block never leaves a crew without a way. With the bridge shut the station listens there, so a jump does not wake it (`SNEAK.DEAF`). The clamp goes along on the convoy. The guards of a warned road count in the waves and with the trucks.

## The river

Samuel, Dec 24: "I don't like that falling in the water just puts you back." On the wide map nobody is put back any more. The rules and numbers are in `src/shared/River.luau`, and `tests_pure/water.spec.luau` checks them.

- **People** swim. The current takes them along at 4 studs a second, and there are ladders with a warm lamp on every bank, so that one is never more than about 38 studs away. Jetties carry them out into the lake. After 12 seconds the cold hurts, and after about 35 it is over.
- **The car** goes down nose first. Whoever sits in it is out at the surface after 2 seconds, or sooner by themselves. From the fifth second on it is washed up on the bank where the first of them climbs out, and one go of 6 seconds under the hood gets it dry. The truck is the same, without the mending.
- **The core** loses 20 on board, never the last 5. Dropped by a swimmer it lies behind the nearest ladder on the bank it came from, so swimming is no way to carry it across.
- **On its roof, or off the map** on dry land: as before.

## How seriously EON takes a crew

`src/shared/Nerve.luau`. Good players won every game, whatever was added, so this is the part that is for them. Every two plugs that come home quickly, to a base that is well, are a step up, three at most, and it goes on from day to day and into the last night. A lost core or day takes one step back.

| Step | What is different |
|---|---|
| 1 to 3 | A guard more, harder fights for the plugs, alarms with less time that cost more, a readier hideout, 45 seconds less daylight |
| 2 and 3 | One more alarm at once, one more drone behind the car, and a quick answer shows one dot, not two |
| -1 and -2 | After alarms, cores and days that were lost: a guard less, longer alarms, hits that cost less. Alone, one more dot for each alarm beaten |

EON says it in the morning, in one line: "You again. I will not need the whole day this time."

`ROGUE_WIDE=1 lune run tools/simulate_hunt 1 all` (or 2, 3, 4) is the table this was tuned by.

Whole games won, of 300, going out for one, two or three plugs. Before is `cloud/hunt-only`. *Same* jumps every time, waits for as many plugs every time, and reads nothing. *Reads* looks at the wall and changes.

| | alone: before | same | reads | 2 people: before | same | reads |
|---|---|---|---|---|---|---|
| New | 36 / 12 / 2 | 41 / 38 / 19 | 42 / 41 / 20 | 34 / 28 / 0 | 45 / 62 / 52 | 56 / 79 / 57 |
| Used to it | 98 / 95 / 74 | 83 / 87 / 96 | 91 / 92 / 97 | 99 / 100 / 88 | 43 / 57 / 83 | 71 / 80 / 93 |
| Good | 100 / 100 / 99 | 32 / 90 / 89 | 83 / 93 / 90 | 100 / 100 / 99 | 12 / 49 / 47 | 68 / 82 / 90 |

| | 3 people: before | same | reads | 4 people: before | same | reads |
|---|---|---|---|---|---|---|
| New | 48 / 44 / 9 | 50 / 64 / 75 | 63 / 78 / 85 | 40 / 24 / 0 | 67 / 74 / 80 | 79 / 90 / 84 |
| Used to it | 99 / 100 / 98 | 48 / 62 / 65 | 77 / 88 / 95 | 99 / 100 / 86 | 35 / 59 / 61 | 65 / 76 / 95 |
| Good | 100 | 20 / 54 / 41 | 90 / 89 / 86 | 100 | 35 / 57 / 41 | 74 / 77 / 90 |

- The players are guesses, and so is what a guard or a harder fight costs them. Read it for the shape, then play it.
- **To watch:** new crews of three and four may have it too easy now, and somebody good who lost no day before loses about one in six.

`lune run tools/simulate_hideouts` plays each of them. `ROGUE_WIDE=1 lune run tools/simulate_hunt` sends the pretend players on them from a whole day.

## The clocks

Samuel, Dec 24: "A lot of the missions seem to have too much time." So each was measured first and set by what it takes.

**Alarms.** Each game has its own seconds by level (`HuntDay.GAMES`), the way there included. Alone there are 1, 1, 3, 4, 4 more. On the first day of a game everybody has 5, 3 and 1 more at the first three levels. Before, all had 32, 29, 26, 23, 21, four more alone, and FOOD 8 and COOLANT 4 on top.

| Crew, by level | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| POWER, WATER | 19 | 23 | 25 | 23 | 21 |
| AVIATION | 21 | 27 | 26 | 23 | 21 |
| RELAY | 21 | 23 | 26 | 23 | 21 |
| SERVERS | 25 | 27 | 27 | 23 | 21 |
| FOOD | 23 | 27 | 27 | 29 | 29 |
| COOLANT | 24 | 26 | 26 | 27 | 25 |
| For two | 42 | 40 | 38 | 36 | 35 |

- At the first three levels somebody used to it has about a third left, somebody good 45%. Before, 60% and 70% at the first.
- Levels 4 and 5 are as they were (FOOD lost 2 and 4). They were tight already: somebody used to it does not get WATER done at 5 nor RELAY at 4.
- Quick is now 40, 38, 38, 36, 34% left (was 55, 52, 46, 40, 34), or nobody could be quick any more.
- A crew that loses alarms gets more back than before (`PACE_SLOWER`, `Nerve.ALARM`).

**In the building**, by the base's own distances:

| | Seconds | Used to it, new |
|---|---|---|
| Flood | 26, alone 32 | 14, 19. Alone 22, 28 |
| Fuel cell | 28 | 19, 26 |
| Eye | 30 | 19, 24 |
| Cable | 30, alone 40 | 16, 22 for one go |
| Gale | 26 | 16, 20 |

**Left alone, because less time is easier:** the siege (24) and the plant (18 a plug). At the plant the waves come closer together for a crew of two or more instead.

**Outside:** DEAD AIR 120 (two used to it take 65, two new 95). The mast 15, alone 20.

## Against the four points

| A game is fun when | Where it is here | What was cut because it failed |
|---|---|---|
| You choose | Go or stay. Which plug. Which console first. Trust or cut | A menu to start a strike: getting in the car is the choice |
| You get better | Six consoles, always the same game at the same place. Quick wins count double. EON steps up when you beat two quickly in a row, and down when one gets through | Fourteen shuffled games. A clock that made fast players wait |
| Winning changes something | Dots, a crossed out place, a plug that takes one of its tricks away | Credits for an alarm |
| Pressure comes and goes | Waves with a breath after each. A calm drive out, a loud one home | Alarms on a fixed timer. Case, errands, duties, siege, flood, cell: all off on this day |

## The games

| Console | Alone | For two |
|---|---|---|
| POWER | Breakers | |
| WATER | Valves | ValvesTwo |
| SILOS | Lockout | Keys |
| AVIATION | Radar | RadarTwo |
| RELAY | Firewall | RelayTwo |
| SERVERS | Isolate | IsolateTwo |
| FOOD, from day 2 | Manifest | |
| COOLANT, from day 3 | Pressure | |

Always the same game at the same place, so they can be learned. Five steps of hard.

How EON fights back in each:

- **POWER:** the load moves, and from the fourth step it throws one back.
- **WATER:** one main feeds three pipes. What one wheel shuts out goes into the two others, and all three needles have to stand in their bands together, twice, and three times from the third step on. In between EON takes hold of a wheel and turns it back, amber first: a hand on it stops that. After each time it sends a surge. All shut is a burst.
- **WATER for two:** one big wheel each, a third pipe that has none, and the needle of your pipe on the other one's screen. EON turns back a wheel nobody holds, and goes for the third pipe while both are held.
- **SILOS:** it plugs one back in. From the second step its signal also jumps to a safety line, with a spark along the rail, each time it loses a cable. A safety line pulled by mistake lets one of its cables back in.
- **AVIATION, hidden drones:** the flights with no radar return are EON's drones under stolen callsigns. Called out, one loses its callsign, a missile runs to it from the base, and it falls. They fight from the first step on: one jams the scope and hides again in a real plane's place, another steals a callsign, and one left alone breaks off and dives at the base (4 seconds, and the launcher is down for a moment). From the third step on, one shot down makes the next jam its own quarter. A shot at a real plane: it calls mayday, 4 seconds are gone and the launcher is held (for two people 8 seconds, and both tubes).
- **RELAY:** the line to the mast lies in fifteen pieces, and a press turns one. While the call is on its way EON turns a piece ahead of it: a press while it is amber holds it still, otherwise there are a few seconds to mend it. When a call is through it burns out a piece of that line and moves the mast. One call has to arrive, two from the third step on. There is always a way (`src/shared/Cyber/RelayPuzzle.luau`).
- **RELAY for two** (`RelayDuo.luau`)**:** every other piece is the partner's. EON's hand on a piece shows only on the screen of the one who cannot press it, so they say its number, or send it with a button. A piece it does turn cuts the call off: 4 seconds, and send it again. Pretend pairs that talk win 57 to 60 times of 60, silent ones 16 to 26 from the second step on.
- **SERVERS** (the server room, at FUSES until Dec 25)**:** the links at the amber box are partly steel, and from the second step it welds the link that would finish the job unless you are quicker. Hitting steel brings the worm on. There is always another way.
- **FOOD:** it goes on writing in the papers once a row is held back, and sometimes it only seems to. Nothing says whether a row was right before RELEASE. A second press lets a row go.
- **COOLANT:** surges, on one gauge at a time, and it jams the vent that is needed next, a second after it turns amber.

**What AVIATION does outside** (`AirDefence.luau`, the gun on the roof in `AirShots.luau`, drawn by `client/AirFx.luau`). Won: the gun brings down the drone on the car's tail if somebody is out (that is the one drone less, not a second one), else the bomber or the spy at the base, else one far out that falls burning behind the hills. Lost: a bomber comes for the base, unless EYES is out, one is there already or nobody is home.

Nothing on these screens says what to do: names and states only.

On the clocks of a second day, alone (`simulate_games`): somebody used to it has 25 to 32 percent of the clock left at WATER and RELAY at the first three steps, and wins the fifth about every other time. Somebody new wins the first step at WATER four times of five and at RELAY every other time, and on the first day, with its longer clocks, nine times of ten at both.

`lune run tools/simulate_games` plays them all with five kinds of players, one of whom does not look. `save` keeps the times for `ROGUE_GAMES=build/games.json lune run tools/simulate_hunt`. `lune run tools/simulate_duo` plays WATER for two, with pairs that talk, do not, or are one.

## What the simulator says

`lune run tools/simulate_hunt 2` plays each kind of day, the last night and whole games with a crew of that size, in about 15 seconds. The players are guesses, so read it for the shape. The table of whole games is in `HANDOFF.md`.

- **A day runs about 4 to 8 minutes.**
- **Early is safest and slowest, two is the middle, three is fastest and risky.** New players who wait for three nearly always lose the game.
- **For the best players waiting nearly always pays.** They win either way. The harder steps on the menu (`Ranks.threat`) are for them.

## For whoever builds on this: who sets what

All on `ReplicatedStorage.Round`. JSON unless it says otherwise, and `""` when there is none.

| Name | Set by | What |
|---|---|---|
| `Hunt` | Hunt.luau | `HuntDay.view`: `{ stage, trace, most, ready, place?, out, plugs, pulled, day, silent?, movesAt?, prep? }`, `prep` once it is found: `{ watched?, shut?, count?, how?, locked? }`. `""` outside a hunting day, so it is also the switch |
| `HuntBoard` | Hunt.luau | `{ book, names, shift }`. `book[watch][line]` is a word |
| `HuntOrder` | Hunt.luau | `{ id, name, word, line, hour, place?, endsAt, seconds }`. Never says whether it is a lie |
| `HuntSay` | Hunt.luau | `{ n, text, tone }`, tone is Good, Bad or Plain. One line of news. `n` goes up |
| `AirShot` | AirDefence.luau | `{ n, what, x, y, z, at, lands, fall }`: what the roof gun fires at. `what` is Bomber, Spy, a chaser's kind or Far. On the drone that is meant, the number `n` |
| `LastNight` | LastNight.luau | `LastNight.view`: the stage, the satellites and which are ruled out, never which one it is. `""` outside the last night |
| `State` (plain) | Game, Hunt, LastNight | `Quiet`, `Assault` (a day), `Result`, `Launch`, `Satellite`, `Switch` |
| `Wins`, `Losses`, `Mood`, `TakeoverStage` (plain) | Game.luau | the score, and how far EON is |
| `Twist` | Game.luau | `{ name, line }` of today's kind of day |
| `Break`, `DayFilm`, `Scene` | Break, DayFilms, Story | the card between two days, the film of a night or morning, the opening or an ending |
| `GameEnd` | Game.luau | `{ title, isWin, days, won, seconds, best?, stats }` for the card at the end |
| `Sortie` | Sortie.luau | the way out: `guards`, `allowed`, `pulled`. `part` says which place |
| `Crises` | Crisis.luau | the live alarms, with their clocks. `quickAt` is the server time up to which beating it is quick |
| `Phase`, `EndsAt`, `Integrity` (plain) | Hunt.luau | 1 to 4 (one more than the notches), when it gets dark, the base |

- Remote `HuntAnswer` on the round, from a client: `(id: number, isTrusted: boolean)`.
- What there is to read is on the map wall: `client/HuntWall.luau` draws a page over it (`MapWall.huntPage`), from `shared/HuntMap.luau`, which takes the country from `shared/MapPlan.luau`. The part `HuntBoard` is gone. The round's attribute of that name is still where the word and the names are.
- During a hunt a low table stands in for the one with a screen, which would hide the wall (`server/HuntTable.luau`).
- The way out: `Sortie.hunt(options)`, `Sortie.endHunt()`, `Sortie.help()`, `Sortie.wake()`. The guards and the machine are in `src/server/Nest.luau`.

## Sound

Music goes by player, not by round (`src/client/HuntMusic.luau`): out of the yard it is Drive until the car is past the trench, Strike at the place, Escape once the core moves. At the base it is Rise1, Rise4 from two plugs on, Doom when the base is low or 40 seconds are left, and Hero for 40 seconds after a core is home. All tracks were in the game before. The set that is likely next loads ahead.

Effects read the round's attributes (`src/client/HuntSound.luau`). `HuntSay.cue` is one of True, Caught, Fooled, Refused, Dead, Trace, CoreHome, CoreLost, Won, Gone, Dark. A line without a cue has the sound of its tone.

## Added on the Mac after the first Studio run (Dec 23, 2026, not published)

- **The win:** `Round.Dawn` = true for 10 seconds before the card. The building jolts, two seconds of dark, the sky goes round to 7 in the morning in 6 seconds, and the Hero music. The clock goes away.
- **Home at speed:** a core on the car counts when it goes past the front door faster than 60, not only when it stops.
- **The core** is offered from 4.5 studs (was 7), so nobody takes it by mistake in front of the last plug. Lifting it still ends the pulling.

## The walkers (`RaidRules.luau`, `Raid.luau`, `client/Walkers.luau`)

One of the troubles of a Siege day, and once on any other day from the second one on, not before the fourth wave.

- Two to six of them come up the road, by the size of the crew. Each pries at a power box on the front wall (7 percent of the base each). Once a box has given they walk in at the garage and go for the door motor (9 percent, and a fire).
- The turret on the shoulder shoots while the hands work: a red line follows, stands still, fires. Two shots in it, or one close blast, take it off. Then the walker comes after whoever is near and hits with both arms. It lifts them first.
- A mast on the roof steers them, with a red line up from it. Five blows or shots, up there, and all of them hang limp for 14 seconds and take double. After 24 seconds there is another one, somewhere else on the roof.
- Two white ones of ours stand by the garage. Their line is blue, they help a little, they can be shot down, and they get up again 12 seconds after the raid.
- A car at speed goes through one.
- At the plant, from the third wave on, one comes over the ground as well (two from two people on, three from four). It has no gun: it goes round what is in its way and hits. No plug comes out while it stands. One that nobody can see for 20 seconds (stuck behind something) gives up and is gone. The same at the station once it knows, and at the depot once the hauler stands, but not alone on the first day out.
- Held (less than 10 percent lost, so at most one box) counts as any other trouble held.

In Studio: `Hazard = "Raid"` on Workspace during a day.

## The helicopter (`HeliRules.luau`, `Helicopter.luau`, `client/Helicopter.luau`, `client/HeliFigure.luau`)

Flown by EON, after the car, on the wide map. On the first trip of a first day always, but only for the core on the way home. After that on more than half of the trips of day one and four in five from the second day on, more for a crew EON takes seriously and less right after a drive that had it. Four in ten of those only come on the way home. One at a time, and with it there only half as many drones.

- It goes by what it hears (an engine, a shot) and by its light. A white light sweeps the road ahead of the car. A quarter of a second in it (a third on foot) and it is red and on you, a tone climbs for 1.2 seconds (1.5 alone), and then nine rounds walk down the road onto where you would be. Swerve, brake, or get under something. 10 off the car for each that hits, 12 off somebody on foot, times 0.7 alone.
- It loses you under trees, roofs, the mill bridge and in the tunnel, and when you stop with the engine quiet and are not in its light. It looks round there, wider and wider, and goes after 24 seconds without anybody (18 alone).
- Near the machine it stays back and circles for up to 40 seconds: there are guards. It comes for whoever shoots at it.
- Shot down by anybody with a gun: 48 bullets anywhere (12 more for each other player out there, 110 at the most), the engine behind the rotor counts double and is out after 12, the tail rotor brings it down after 20. The lamp is out after 6: then it finds only what is loud and only close, and has a thin red line instead. It comes down on open ground, at least 18 studs from any road, never near the base, lies there for 80 seconds, and stays down for that day.
- No word and no marker for any of it, only the brackets every target has.

The mesh is `assets/helicopter` (`build_helicopter.py`, not uploaded). Once `assets/roblox_ids.json` has it as `RogueHelicopter`, `tools/make_models.py` writes `Models/Helicopter`, and `HeliFigure.luau` takes that instead of its parts. `tools/show_helicopter.luau` and `.py` draw the parts.

In Studio: `HuntHeli = true` on Workspace sends it on every drive, and at once if somebody is out there.

### The pursuit (`HeliRules.luau`, `RoadAhead.luau`, `client/ChaseFx.luau`)

Samuel, Dec 24: "The helicopter can feel like need for speed but with the ai takeover twist." The twist is that nobody sits in it.

- **It gets bolder.** Every second in its light adds to `heat`, twice as fast under 50 studs a second. Cool, it hangs to one side. From 0.35 on it sits on the tail, 27 up. From 0.7 on it also swings round in front, 24 up over the road, and looks back. It rests less between two bursts. After a car it flies 178.
- **It knows the road.** The nine rounds follow the bends of the map, not a straight line. Whoever holds the line is walked over. At a junction it reckons with straight on: turning off is the surprise.
- **It learns.** Left, right, brake or boost: twice out of a burst the same way, more than any other, and the next one bends over to there. It keeps that all day.
- **It is heavy.** A hard stop (50 lost, under 48) with it close and it goes on over you, light and all, for 1.4 seconds.
- **It loses you** under the tunnel's roof, the mill bridge, trees and house roofs: 0.9 seconds under something and the light swings away, it is deaf for 4.5 seconds, the music and the world step back. Not again for 14 seconds.
- **The dart.** Only for a car it has seen boost in the last 4 seconds: its red light goes blue, the tone sinks for a second (1.3 alone), and a blue spark comes down in half a second. Within 11 studs of it the boost is out for 6 seconds. Never twice without a burst in between, and 20 seconds apart. Brake, or swerve late.
- **In the car:** a low rumble, specks of dust, a rush of air at each post and tree, dust behind the wheels, sparks along a wall, the wash of its rotor. The lens opens to 95 on the boost. With reduced motion there is no shaking and no dust at the glass.
- EON says a line over the radio when it has learned something or lost you, at most every 45 seconds. No other words.

`lune run tools/simulate_chase` flies it after three drivers on all twelve ways. Full throttle meets it 0.9 times a way (a dart or a burst), so about twice out and home. Somebody at 120 meets 1.5 bursts a way and loses 5 of the hull, 35 at the very worst. It costs no time.

In Studio: `HuntChase = true` on Workspace. Get into the car and drive away from the base: it comes whatever the day, with no strike on, bold from the start, and another one after that.

### EON's hold on the road (`RoadTrapRules.luau`, `RoadTraps.luau`, `client/RoadTrapFx.luau`)

Off switch: `Config.RoadTraps = false`. Only on the wide map, only with drones or the helicopter after the car, never for the truck.

- **Seldom**: at most one on the way out and one on the way home, at least one of the two is allowed, both about one time in four. None on the first trip of day 1, and none while somebody is in the car who has not been out before. It is often less: the car has to come past one of the places.
- **Barrier** (2): the lamps on both posts go red, a motor runs, the board beside it changes from ROAD OPEN to words of EON's, and the arm on the car's side comes down. Through it costs what a post costs. The other side stays open.
- **Truck with nobody in it** (2): parked at the verge. Its lamps come on, the engine starts, and it pulls across. Straight on into it is 14 off the hull (less alone); 9.5 studs stay open at the far side. Fast past it is a near miss and gives thruster heat back.
- **Leaning poles** (4), these are for the crew: a transformer pole on a striped prop beside the road, sparking while something is after the car. Through the prop, or three shots, and it falls along the verge and blows: drones within 62 studs drop, and a helicopter within 80 is blind for 8 s. They stand again on the next trip.
- The computer at home breaks the pursuit too (`HeliRules.blind`, `isDecoy`): a flood lamp in its eyes loses them as a good hiding place does, and a siren cools it while it goes there.
- **Street lamps**: with the helicopter bold (Stage 2) the ones ahead go red and each goes dark as the car passes. Each client does that for itself.
- Every trap goes off early enough for the real car to get round it at 60 to 185 studs a second with 0.45 s to understand it, and never with a jump still to come (`road_traps.spec.luau`).

In Studio `HuntChase = true` lets every one of them go off each time.

### The launch, for a crew (`Cyber/AbortDuo.luau`, `client/MiniGames/AbortTwo.luau`)

With two or more in the game the count is stopped at two places: an arm at the core, an arm at the silo desk. First each shuts a missile of their own, both at once. The third needs both arms down together, and one that is down works loose after 7 to 9 seconds unless a hand is on it. An arm is 1.6 times as heavy as alone. Red has to last 0.4 seconds before it bites, for the way to the server. Torn away costs 2 seconds. With nobody at one end the other player has both arms.

### The core's cut-off (`server/CoreLever.luau`, `HuntDay.cut`)

A lever in the corner behind the core, in the server room. It can be pulled once a day, while an alarm is on: every alarm goes, except those for the missiles. It costs a dot, the lights for 7 seconds, and the next wave is one console bigger. In the simulator (`CUTS=0.7`) it does not make games easier: it is for the moment when two or three things would be lost at once.

### Walkers on the road (`RoadWalkerRules.luau`, `RoadWalkers.luau`)

Off switch: `Config.RoadWalkers = false`. Only on the wide map, never for the truck.

- **From the first trip on**: once on the way out, once on the way home (not on the first way home, that is the helicopter's). One on day 1, two on day 2, three on day 3, one more for four people or more. The last is a heavy one on the way home of day 2 and always on day 3.
- They wait off the verge at one of six places and walk into the car's lane 2.4 seconds before it is there. 0.9 seconds before, they have made up their minds, so they can be steered round. Every second one takes the other half of the road.
- At 32 studs a second or more the car goes through one: 4 off the hull, 16 for a heavy one. Fast and close past is a near miss. Beside a car that crawls or stands they hit it: 7 or 12 a blow. They can be shot, and they go for people on foot.

In Studio `HuntChase = true` has them at every place.

### A guard that goes over (Turncoat.luau, TurncoatRules.luau)

Two or three minutes into the day EON gets into one of the two white guards. Its eye flickers
between blue and red for 11 seconds and it jerks: whoever holds a hand on the battery on its back
by then keeps it. After that its eye is red and it comes in by the garage after whoever is near,
or breaks the door motor when nobody is. From day 2 it also fires. It can be shot down (gone for
the day) or had back: it stands still for 2.8 seconds after each blow, long enough to get behind
it. One that was had back cannot be taken again and shoots twice as fast at EON's walkers. Once on
day 1, twice later, never both guards, never while a raid is on or nobody is at home.
In Studio: HuntTurn = true on Workspace, once the day runs.

### A guard that comes along (Escort.luau, ESCORT in RaidRules.luau)

"With me" on one of the two, and it walks with that person round the base and shoots at the
nearest thing it can see, once in 3.2 seconds, as hard as a pistol. Only one at a time. It waits
when they go up or down a floor or leave, and goes home after 20 seconds of that. While it is
away its box has nobody by it, and EON can still get into it, right behind them.

## The dust storm (`StormRules.luau`, `server/Storm.luau`, `client/Storm.luau`)

Once a day: on the first for certain, 125 to 185 seconds in, later three days of four. A wall of
dust is seen for 22 seconds, then it is here for 70 to 90.

- **For the crew:** the helicopter cannot fly and turns back (it comes again when the air is clear),
  guards see half as far, and a search lamp takes twice as long to be sure. A good time to go.
- **Against it:** the road is hard to see, and from day 2 walkers come out of the dust, if nothing
  else is on and somebody is at home.
- Its colour is its own, not the light's. Indoors a quarter of the haze is seen. The wind is
  WorldSounds' own, louder. In Studio: HuntStorm = true on Workspace, once the day runs.

## Things that work and have no use (`Fixtures.luau`, `client/Keyboards.luau`)

Clicked on, they move and make a sound. No marker, no word on the screen.

- The doors of the freezers, containers, radio huts and cupboards are part of their models, so a real one hangs just in front of each, with something dark behind it. `FRONTS` has the measures, out of the model scripts. Where something stands before it there is none.
- On the walls, in turn: a lamp with its switch, a box of breakers, a valve with a hand wheel, a knife switch.
- The desks' keyboards have real caps, no letters, there only within 42 studs of the camera. A few go down when clicked on, and they keep going in front of whoever has a panel open.

Not seen in Studio yet (Dec 24): how the doors sit on their models, and what the walls get.

## The range (`RangeRules.luau`, `Range.luau`, `client/Range.luau`)

East of the base, with a bench to stand at. Six steel plates ring, fall and stand up again. A shot at the gong begins a run: ten plates, one at a time, each up for a shorter moment than the one before. Only whoever rang can hit them. The board has the last run and the best one since the server started. It gives no points and touches nothing in the round.

## The code book (`HuntOrder.luau`, `HuntTable.luau`, `client/CodeBook.luau`)

Twelve words on a page on the table: a column for each of the three lines the phone has, a row for each watch of the day. A call shows its line and its time, as a telephone does, and the word has to be the one in that square. EON has seen pages of it: four of five of its wrong words are on the page, in another square. A lamp on the table is lit while the phone rings, for 28 seconds. When EON moves, the page is turned.

## One game from the first second

The opening used to be a mode of its own that then switched to the hunt. Now the round's `OnShift` puts the map on the wall and the code book on the table from the start, the first alarm is the first dot of the trace, and day 1 has no title film.

## Nothing says what to do

Markers show where and how far, and a clock if there is one. The words (TAKE THE JUMP, GO ROUND, SHOOT THE TURRET, SPRAY IT, DRAW YOUR GUN) are gone, and `NestRules.where` and `Hideouts.where` give a place only.

## The missiles (Dec 24)

Samuel: "The silos launching should basically be game over. And be the biggest deal and more
later in." `src/shared/Silo.luau` has the rules, `HuntDay.luau` and `LastNight.luau` both use
them, and `src/server/SiloNews.luau` tells the screens (round attribute `Silo`).

- SILOS is not one of the usual alarms any more. EON goes for it when it holds enough of the
  rest: 4 systems on day one, 2 on day two, 1 on day three, and on day four without waiting.
- Its first hack opens the doors. The base is not hurt by it. One other wave later comes the
  second, for the launch code.
- Lost too, the count begins: three tries, each harder and shorter than the last (32, 27 and
  24 s, a little more alone). With two or more people the last one is the two keys. Nothing
  else happens as long as it counts, and no clock waits for anybody.
- Beaten at any step the doors shut again and there are two dots for the trace. Stopped in the
  count, EON leaves it alone for the rest of the day.
- At zero the missiles go, and that is the end of the game: THE LAST WAR.
- The last night begins with the doors open, and after 20 s the count begins, every time: so
  every game has it once, however good the crew is. The rocket's clock waits meanwhile.
- In `tools/simulate_hunt.luau` (games) a new crew loses the base to a launch in about one
  game in ten, and people who know the consoles hardly ever do.
- In Studio, on Workspace: `HuntSilo` = "Doors", "Open" or "Count" on a hunting day, "Shut" for
  a last night without it.

## The computer on the middle table

It is back, all the time (`client/Screens.luau`), and the code book lies in front of it.

## Mission control (`WatchRules.luau`, `Watch.luau`, `WatchFixtures.luau`, `client/Watch.luau`, `client/WatchMap.luau`, `client/WatchFx.luau`)

While somebody is more than 70 studs out on a strike, the screen on the middle table has the country live, and one of those at home can use the computer (V). It shows the car or the truck, people on foot, the drones after them, the helicopter, and the machine once it is known. Fifteen things out there can be clicked on. All of a kind load together.

- **Siren** (five: the water tower, the level crossing, the dish, the dam, the cooling tower): 7 seconds, loads in 26. A helicopter within 240 studs hears nothing else and goes for it, drones within 170 too. Once the red light is on somebody it is too late.
- **Lamp** (six street lamps): one flash of 1.1 seconds, loads in 16. A helicopter within 72 studs just then is blind for 4.5 seconds, red light or not. The lamp is dark until it has loaded.
- **Shutter** (both ends of the mill bridge and of the tunnel): down in 0.9 seconds, up again after 7, loads in 22. Drones behind it have to wait, one right under it is crushed. Anybody on their way to it, or under it, opens it again, and then it is used up. So it has to come down behind them.
- **EON lies** from the second day on, as long as it has RADAR and somebody uses the computer: first after 9 to 16 seconds, then 18 to 34 seconds after the last one, for 9 seconds. Either a helicopter that is not there (dead straight, always 62 studs a second, over everything), or the real one moved by 130 to 190 studs.
- **What gives it away:** a beam goes round once in 4 seconds, and whatever is real throws a ring from where it really is. A ghost throws none, a moved one throws it somewhere else. The server sends no word about which it is. Those out there can say what they see.
- Alone, or with everybody out there, nobody can use it, and nothing about it does anything.

In Studio, on Workspace: `HuntWatch = true` is a strike that is not there, for the screen (`WatchDrill.luau`). `HuntWatch = "Horn"`, `"Flood"` or `"Gate"` sets off the nearest of those.

## The lights go out

`shared/ProwlRules.luau`, `server/Prowler.luau`, `client/ProwlerFx.luau`. Once a day (twice
from day 3) EON cuts the lights and a walker with no gun is in the hall. It stands still
while a flashlight is on it, in plain sight, and comes for people while none is. Either MAIN
SWITCH, held for 2.6 seconds, brings the lights back and it falls. In a crew one lights and
one goes for the switch. Somebody alone can dazzle it: two seconds of light hold it for three
and a half more. After 48 seconds the emergency power is up, and that costs the base 9.

Never during a hazard, a storm or a raid. In Studio: Workspace `HuntProwl` = true.

## The siege walker

`shared/SiegeRules.luau`, `server/Siege.luau`, `client/SiegeFx.luau`, model `assets/industry/siege.py`.
Once a day, 325 to 370 seconds into the first one. It walks out of the dark past the town, over
the field, and stands 70 studs before the door. Both sides work out where it is from the clock.

- **Armour:** four plates, two in front and one on each side. Each comes off by itself and
  leaves a glowing vent. Three vents burst and it is down. A plate cannot be hit from behind,
  so somebody has to go round it.
- **Its gun:** 4.2 seconds of charge, then 5 (later 6) off the base. Enough hits in the open
  muzzle and that shot is lost. After six shots it walks away.
- **Its mortar:** at whoever is outside, 2.5 seconds in the air, with a red ring where it lands.
- **Its feet** hurt whoever stands under them.
- Somebody alone gets no new alarms while it is there. A crew does.

Never begins during a hazard, a storm, a raid or with the lights out. In Studio: `HuntSiege` = true.

(EON's roadster, from version 23, was taken out: Samuel, Dec 25, "works terrible. Maybe scratch
it". It is in git before this.)

## No two days alike (Dec 25, for version 24)

Samuel: the start felt like the same sequence every time, and the bomber that hung over the base was dumb.

- **How a day begins** (`shared/DayPlan.luau`, `server/Today.luau`): one of six, never the same twice in a row. A console, walkers already on the road, bombers in the air, the phone, a long quiet and then two at once, or two at once right away.
- **The big things** (storm, dark, siege walker) come in a shuffled order. It was storm, dark, walker on every first day.
- **Bombers are a convoy** (`DroneRules.convoyAt`, `Drones.startConvoy`): 4 alone, 5 for two, up to 9. They fly straight over the base and each drops one bomb. 2 of 4 shot down (3 of 5, 4 of 7, 6 of 9) and the rest turn back. All of them through costs 16%. They keep to lanes clear of the rocket and the comms tower. In Dead air it is still one, straight at the tower.
- **Walkers have a temper** (`shared/MindRules.luau`): bold, wary, curious, sly. They stop to look about, turn to shots, step aside when hit, size somebody up, come round the side. How they attack and warn is unchanged.

## Waves of machines (Dec 25, for version 25)

Samuel: it could feel like a zombie game with evil bots, helicopters and drones. "They can either come to the base or guard critical points on the map or chase you."

- `shared/HordeRules.luau` has the numbers, `server/Horde.luau` runs it, `Config.Horde` turns it off. In Studio `HuntHorde` = a number on Workspace begins that push.
- **Low survival rates** (Samuel, Dec 25: "I need low survival rates"). Do not soften the waves to get old win rates back.
- **Three jobs.** Breakers tear at the front of the base (up to 40% a wave). Hunters come for people, spread over the crew and from all sides, into the hall too. Guards stand round a **relay**, and as long as it stands the rest keep coming: nine shots bring it down.
- **When:** the first 34 to 48 seconds into the day, then 34 to 48 seconds of quiet. While one is on no new console rings, and none for 14 seconds after it.
- **How hard:** up to 16 standing at once, each wave tougher (15%) and faster (5%). Somebody alone meets machines that take 1.4 times as much.
- **Beaten:** 3% back for the base and one dot on the trace. Not beaten after 110 seconds they are called back.
- **The helicopter** comes with every second wave and with all late ones, and shoots at whoever is in the yard or on the roof. On the road it comes on 3 drives in 4 or more.
- **The garage door** (`shared/DoorRules.luau`, `server/GarageDoor.luau`) opens for people and shuts behind them. Machines beat it in: dents, then holes, then it falls. Five seconds with the wrench put half of it back.
- **They smash things** (`server/Smash.luau`): the hall's screens, and the parked car. A smashed desk is no use until it is repaired. The car mends itself only slowly, and not until 10 seconds after a hit.
- **Two guns on the roof's front edge** (`server/RoofTurret.luau`) are there to be used. They run hot.
- **Down is down for the day** (`server/Downed.luau`), until somebody spends five seconds helping you up. You watch the others meanwhile. Nobody left standing: the day is lost.
- **The car shows it**: dents and cracked glass below 78, a wreck below 40, on fire below 22.
- Simulated day 1, before the door and the roof guns were in: new players win 0 to 2%, used to it 27 to 50% alone and 0 to 22% in crews, good ones 82 to 87% alone and 3 to 63% in crews. Somebody good and alone still wins too often.
- Two real clients try it all with `tests_play/NewPartsServer.server.luau`.

**Drones after the car** fly each in their own way (`shared/FlyRules.luau`): eager, nervous or cunning. They weave, jump aside when hit, hang back when one near them falls, and some dive only for show and mean it the next time.
