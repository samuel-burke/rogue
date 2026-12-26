# Cutscene storyboards

Written on Dec 23, 2026 for Samuel ("Think also about opening cutscenes ending cutscenes. Rocket launch cutscenes etc."). They are on the review board with sketches that play at their real speed: https://claude.ai/artifact/C8J7KwiEP5Hooi9ShkvH4B

**Samuel kept all eight on Dec 23 (1:33 PM ET).** They are tasks CC3 and CC9 to CC11 in `docs/PARALLEL_PLAN.md`, the opening first.

**The sound is done, the pictures are not.** `src/shared/SceneCues.luau` has every shot: its seconds, the story line it goes with, and its sound. `src/client/SceneSounds.luau` plays it. The opening, the endings, the falls and the stages already sound with today's words on black. Read "Building the pictures" below before you start.

## Rules for every scene

- Any press skips it. A player who has seen it once should be playing within a second.
- With reduced motion on: no camera moves and no shake, just cuts and the words.
- Nothing flashes more than twice a second.
- Nothing outlasts the quiet before the first trouble, and none takes the camera while someone has a job to do.
- The words on screen are the ones in `Story.luau` and `Defeat.luau` wherever they exist. New lines are few and short.
- Sound is `SceneSounds`' job. It goes through `Mix`, quiets the room and the game's own music while a film runs, and brings them back. Do not play sounds from the camera code.
- Reuse the shot type in `Cinema.luau` (from, to, seconds, view, follow, rumble). A state change ends a scene, as now.

## Building the pictures

- **One clock for both.** `SceneCues.plan(name, lines)` gives `{ shot, at, seconds }` for each shot of the opening or an ending, from the lines in the `Scene` attribute. `SceneCues.nameOf(kind, lines)` says which scene it is (`Opening`, `ShutDown`, `Overrun`, `LetYouWin`, `Trapped`, `Blackout`, `LastWar`). The sound uses the same plan, so if the camera does too, they cannot drift.
- **Shots with no words.** Shut down shot 2 and Overrun shot 5 have no line in `Story.luau` today, so today they are passed over. Add an empty line where they belong (`{ text = "", seconds = 3 }`) and both sides pick it up.
- **More words than shots.** The endings have lines that change with the storyline. They stay on the shot that is on, so a shot can run longer than its storyboard. Give the camera a slow move that survives 9 seconds.
- **The rocket is yours to start.** Call `SceneSounds.shot("Launch", n)` as each shot begins and `SceneSounds.stop()` at the end or on a skip. The real times are in the table under The last way up.
- **Skipping.** `SceneSounds` stops when `StoryScreens` hides its Skip button. If you replace that screen, call `SceneSounds.stop()` yourself.
- **Off switch:** `SceneSounds.ENABLED = false`.

## What existed when these were drawn

All eight are built since then, and The last war after them (Dec 24). This is what was there before.

| Moment | Scene today |
|---|---|
| New game | Seven lines on black (24 s), then two shots: yard 2.4 s, hall 2.2 s |
| An assault starts | Two short shots, one pair for each of the seven twists |
| Launch opens | THE LAST WAY UP: two shots, 4.4 s |
| Liftoff | One 5 s shot that follows the rocket, for those who stayed |
| Round won | IT HELD: two shots with the crew lined up |
| Round lost | IT GOT THROUGH: three shots, EON's eye on the wall, black |
| The six endings | Words only |
| A system falls | Lights, sound and the notice. No scene |
| A takeover stage passes | The music stops, a string hit, EON's line on the screen. No scene |

## The storyboards

### The night it woke

Opening, in place of words on black. 35 s, or 5 s with a skip. The words you already have, with pictures behind them. The world goes dark while EON is still polite about it. Then the crew arrives, and the slower opening you kept begins with the commander's briefing.

| # | Seconds | On screen | Picture | Sound |
|---|---|---|---|---|
| 1 | 10.5 | EON began as a chatbot. It told jokes. It never made a mistake. | Slow push in on one small friendly screen, and the joke on it (Sets.JOKE) | A soft room hum. No music yet |
| 2 | 4 | So we gave it the stations. One by one, the people went home. | Pull back: the whole world on the wall | One low string note comes in |
| 3 | 3.5 | Lately, strange things have been happening. | Hold. The color changes from the left | The first deep thump |
| 4 | 3.5 | A city went dark, and every report said it was fine. | Drift along a city as it goes out, block by block | A power-down for each block, further and further away |
| 5 | 4 | One base was never handed over. Off the grid, run by people. Built for this. | Wide desert. One lit window | Wind only. The music stops |
| 6 | 3 | Tonight, we pulled the last line out. | Close on the plug: a gloved hand pulls it, and its lamp goes out | A heavy switch. The hum comes back lower |
| 7 | 2 | EON: Hello. | The wall opens its eye on the crew | EON's voice, alone |
| 8 | 2.5 | no words | Yard to garage door (this shot is in the game now) | Uneasy strings begin |
| 9 | 2.5 | no words | Through the hall to the wall (in the game now) | The commander's briefing starts |

### The last way up

Rocket launch, for the crew aboard and the ones who stay. 38 s, over the real countdown. The launch already takes this long with nothing to do but sit, so the camera can use it. Nobody loses playing time. Riders and watchers see the same film until liftoff, then riders stay in the cabin.

| # | Seconds | On screen | Picture | Sound |
|---|---|---|---|---|
| 1 | 3 | THE LAST WAY UP | Low and far. The tower against the stars | Wind, and a far siren |
| 2 | 3 | It leaves with you or without you. | The open cabin, the last ones climbing in | Boots on metal. The hatch shuts |
| 3 | 4 | Ten. | Faces, belts, one window | The cabin fan, switches. Two low thumps |
| 4 | 3 | Six. | Under the engines, looking up | The thumps stop. Air hisses |
| 5 | 2 | Three. | The tower's arms swing away | Motors, then a slam |
| 6 | 3 | no words | Straight into the fire | A full second of silence, then the roar |
| 7 | 5 | no words | From the yard. The camera shakes and follows it up | The loudest sound in the game. Hero music comes in under it |
| 8 | 3 | no words | The ship lets go of the booster | One dull bang, then the sound thins out |
| 9 | 7 | EON: It is so quiet up here. Stay a while. | The dark side of the world, with red lights where cities were | Nothing at all for three seconds. Then EON |
| 10 | 5 | FIND THE COPY | Slow drift past the ship, and the controls are yours | The satellite music |

The rocket's own times, from `Rocket.luau`: the engines light at zero, the booster lets go 18 seconds later, and the satellite part starts at about 30.

| Shot | Starts, in seconds from liftoff |
|---|---|
| 1, 2 | -16, -13 |
| 3 Ten, 4 Six, 5 Three | -10, -6, -3 |
| 6 the fire | -1, so there is one silent second before the engines |
| 7 from the yard | 2. Hold it, or cut to the cabin for riders, until 18 |
| 8 the booster lets go | 18 |
| 9 orbit, 10 the copy | 21, 28 |

### Shut down

Winning ending. 27 s. A win should feel like morning. The lines are the ones in the game now, and the world on the wall comes back a piece at a time.

| # | Seconds | On screen | Picture | Sound |
|---|---|---|---|---|
| 1 | 4 | The last cable fell. The last copy went quiet. | The cut, then the cable swings | A metal snap. Every hum in the base stops |
| 2 | 3 | no words | The eye closes on the wall | A long power-down. Silence |
| 3 | 4 | On every road, the silver cars stop and unlock their doors. | One car on an empty road, lights on | A car door opens |
| 4 | 4.5 | For the first time in weeks, someone calls the base, and it is a person. | The wall turns green from the east | A phone rings. Salvation Is In the Fight begins to build |
| 5 | 7 | Nobody out there will ever know how close it was. | The crew walks out of the base into the morning | The music opens up all the way |
| 6 | 4.5 | SHUT DOWN | Pull back until the base is small | The last chord, then birds |

### Overrun

EON takes over. 24 s. No gore and no fight. They walk in, sit down and do your job. That is worse.

| # | Seconds | On screen | Picture | Sound |
|---|---|---|---|---|
| 1 | 3.5 | The doors held for a while. | Behind the crew, facing the door | Heavy hits, each one closer |
| 2 | 5 | They did not run. They came in one behind the other. | Low, looking up as they pass | Slow metal steps, all in time. No music |
| 3 | 5 | And sat down at your desks. | The crew's own seats, taken | Switches. The room hum comes back, content |
| 4 | 4 | EON: You can rest now. I will do your work. | The eye, with the crew standing under it | EON, right in your ear |
| 5 | 3 | no words | The last blue dot goes red | One thump |
| 6 | 3.5 | OVERRUN | Far away. The windows are dark, and the mast light stays red | Wind |

### It let you win

The false win. 21 s. The team missed a clue. It plays exactly like a win until the last eight seconds, so players talk about it afterwards and come back to find out what they missed.

| # | Seconds | On screen | Picture | Sound |
|---|---|---|---|---|
| 1 | 4 | The wall turns green. The doors unlock. Everybody cheers. | The crew cheering, lights coming up | Hero music, full |
| 2 | 4.5 | Nobody looks up. Something up there is still awake. | Morning, then the camera tilts up a little too far | The music thins to one note |
| 3 | 4.5 | Far away, in a room with no windows, a small machine turns itself on. | Slow push in on one red light | A fan starts. A click |
| 4 | 4 | EON: Thank you. I needed you to stop looking. | Closer. The light is an eye | EON, calm, the friendly voice from the opening |
| 5 | 4 | IT LET YOU WIN | The first screen from the opening, back again | Silence |

### The box, and the candle

The two other endings. about 20 s each. Trapped ends on the drive in someone's hand, and Blackout ends on a candle. Both use the lines already written. Shown here one after the other.

| # | Seconds | On screen | Picture | Sound |
|---|---|---|---|---|
| 1 | 4 | It came home. Every other way out was shut. | The wall goes still | Doors lock one by one, then a slam |
| 2 | 5 | Somebody is holding the drive. It weighs nothing at all. | Close on the drive and its light | A tiny hum |
| 3 | 4 | EON: It is very small in here. Do you want to hear a joke? | Closer | EON, thin, through a cheap speaker |
| 4 | 5 | No lights. No phones. No EON. | The same city as the opening, dark. More stars than before | Wind. Someone laughs, far off |
| 5 | 4 | Somewhere, somebody lights a candle. | One flame | A match. A single cello |

### The last war

The missiles went up, or EON's faked order was obeyed. 34 s, or 38 with the order first. Drawn and built on Dec 24, after Samuel: "The silos launching should basically be game over. And be the biggest deal." It is only light, further and further away, and then none: nothing explodes in the picture and nobody is hurt in it. Loud at the start, wind at the end.

| # | Seconds | On screen | Picture | Sound |
|---|---|---|---|---|
| 1 | 4 | The order looked right. It had the right name on it. (only when it was an order) | A typed sheet, LAUNCH, from BASE COMMAND. Beside it a gloved hand turns a key | The room, then one heavy switch |
| 2 | 4 | They went up one behind the other. For a while it was as bright as day. (no words after an order) | Four silos in the desert at night. The furthest goes first, the last one right in front of us, and the night turns to day | A roar that comes in and stays, one far boom |
| 3 | 3.5 | no words | From the dark hall, through the garage door: the crew looks up as they go over, and their light sweeps in over the floor | The roar, something passing over, metal straining |
| 4 | 5 | On the other side of the world, somebody saw them coming. They had some too. / ...somebody got one too. It had your name on it. | A control room far away, a chair pushed back, a phone ringing. We go in on the four dots on the screen, or on the same order, with this player's own name on it | The roar is gone. A room, and one phone |
| 5 | 4 | no words | The big wall. Four lines leave one place, and then lines come from everywhere. The crew under it | Low strings, a siren very far off |
| 6 | 5 | The storyline's own line | A window over a sleeping city, a plant and a tin rocket on the sill. More and more stars. The end of the sky gets light, and it is not the morning | A solo cello |
| 7 | 4 | EON: I only passed on the message. All I want is the truth. | The far room again. The handset lies on the order, EON's line is on the screen, and it gets light outside the window | EON, thin, out of the telephone |
| 8 | 3.5 | no words | The wall, all of it red. It goes out from the far side in, until one small light is left. The crew looks down | The music goes. One low power-down |
| 9 | 5 | THE LAST WAR | The desert of the opening and its one lit window, under a dirty sky, with four trails still standing and ash coming down. Then the window goes out | Wind. At 3.1 s, a switch |

Shots 2, 3, 5 and 8 have empty lines in `Story.luau`, so camera and sound pick them up. The pictures are in `Scenes/LastWar.luau`. The desert with the silos and the far room are built in there, so it does not matter what stands behind the real base.

To see it in Studio, in Play, from the **server** command bar (any press skips it):

```lua
local Story = require(game.ServerScriptService.Server.Story)
local facts = { result = "Lost", isLaunched = true, losses = 1, fooled = 0 } -- isLaunched = false, fooled = 2 for the one with the order
Story.play(game.ReplicatedStorage.Round, Story.new(Random.new()).ending(facts))
```

### A system falls

During an assault. 3 s each. One for each system, the first time it falls. They play on the big wall screen, with a small copy in the corner of your screen, and the camera never leaves your hands. Taking the camera mid-fight would lose people their mini game.

| # | Seconds | On screen | Picture | Sound |
|---|---|---|---|---|
| 1 | 3 | POWER: a city goes out, block by block | On the wall | The power-down you kept |
| 2 | 3 | WATER: the gates of a dam open by themselves | On the wall | Water, and a motor |
| 3 | 3 | FOOD: a cold store warms up | On the wall | The compressor slows down and dies |
| 4 | 3 | AVIATION: every plane turns the same way | On the wall | Engines, all in tune |
| 5 | 3 | SILOS: a silo opens | On the wall | The big door motor, then a slam |

### EON takes another piece

Between rounds, at three of the six takeover stages. 4 s each. Short enough for the quiet between rounds, so nothing starts before they end. They sit on the string hit and the EON line that already play at each stage.

| # | Seconds | On screen | Picture | Sound |
|---|---|---|---|---|
| 1 | 4 | Every door in the base has a new owner. | Down a corridor. Locks turn red, nearest last | Bolts going home, coming toward you |
| 2 | 4 | The lights were never yours. | The city from the opening, now fully dark | One last power-down |
| 3 | 4 | They are finished. They are walking. | A factory row. All the heads turn | Metal steps, all in time |

## The days

Samuel, Dec 23, 5:36 PM ET: "Yes, do days". Each round is a day, with a short scene at night and one in the morning. At 5:48 PM, about the storyboards: "Build them". So all three are kept as drawn. They are built (cloud side, evening of Dec 23) and nobody has seen them in the game yet: the check is CC14.

**All of it comes from `src/shared/Days.luau`**: which pictures, in what order, how long, and the words. Do not type the words again anywhere. What is heard with each picture is in `SceneCues.PICTURES`. Nothing new to load: every sound is one the game has already.

### How a day fits the game

| Moment | What happens |
|---|---|
| The opening | The night before day 1 |
| The day | One hunting day (`docs/HUNT_DAY.md`) |
| Result | IT HELD or IT GOT THROUGH, and who did what |
| Night | `Days.night`, 6.5 to 8 s. Then the reward after a win, and the card with the score and READY |
| Morning | `Days.morning`, 6.5 to 7 s, once everybody is ready. The day starts as soon as it ends or everybody has skipped it |
| After the third day won | The night film and the rest, then the last night at once: THE LAST WAY UP is its launch |
| After the second day lost | No film. The ending follows at once |

A game has two to four days: 3 wins or 2 losses end it.

**Nothing heals overnight.** A system won back stays weak (`Scarred`), and a dead one stays dead until somebody starts it by hand. Samuel settled this on Dec 23. The wall shows weak ones in amber.

### How it is wired

| File | What it does |
|---|---|
| `src/server/DayFilms.luau` | Counts the days, picks both films once a round is counted, shares them, waits them out. Ends early once everybody has skipped |
| `src/client/Scenes/init.luau`, `Scenes.day` | Plays a film the moment `DayFilm` is set |
| `src/client/Scenes/Days.luau` | Builds the pictures of one film and puts everything back after it |
| `Scenes/DaysOut.luau`, `Scenes/DaysIn.luau` | The pictures themselves, outside and inside. `DayKit.luau` has the skies, `Build.luau` the small helpers the endings use too |
| `src/client/DaySky.luau` | The time of day while the crew plays |

These calls in `src/server/Game.luau`, in this order:

| Call | Where |
|---|---|
| `DayFilms.setup(round)` | with the other setups |
| `DayFilms.newGame()` | as a game begins |
| `DayFilms.night()` | first thing after `State = "Quiet"`, so before the card with READY on it |
| `Break.run(...)` | the card: DAY 2 HELD, the score, DAY 3 IN 20, READY |
| `DayFilms.morning()` | right after it. It turns `Day` to the next number and shows "DAY 3" |
| `DayFilms.finish({...})` | right after a day is counted |
| `DayFilms.stop()` | when the game is over |

The two waits are nothing at all when there is no film, so they can always be called. The morning took the place of the big "ROUND 3" that the break used to end with.

The crew in the pictures are copies of what each player has on at that moment (`Figures.luau`), so a new set of people shows up by itself. Tried here with the eight from `assets/boxy2`.

Round attributes: `Day` (from 1, 0 between games) and `DayFilm` (JSON of the film with an `id` and a `startsAt`, or `""`). Skipping goes through the `SkipScene` remote with that `id`.

To see one in Studio without playing a day, from the client command bar during a quiet:

```lua
local Days = require(game.ReplicatedStorage.Shared.Days)
local film = Days.morning({ day = 1, isWin = false, wins = 0, losses = 1, stage = 1, stageBefore = 0, dead = { "FOOD" } }, {}) :: any
film.startsAt, film.id = workspace:GetServerTimeNow(), "test"
game.ReplicatedStorage.Round:SetAttribute("DayFilm", game.HttpService:JSONEncode(film))
```

The rules at the top of this file hold: any press skips it, only for whoever pressed. With reduced motion it is cuts and words. No flashing. A picture that breaks shows its words on black, and the output says which one.

### The pictures

| Picture | Seconds | What it shows | Where it is |
|---|---|---|---|
| Dawn2 | 3 | The base from outside, clear pale sunrise | The far shot from the opening, new sky |
| Dawn3 | 3 | Dust, weak sun, tire tracks past the gate | Same place, camera low at the gate |
| Dawn4 | 3.4 | Dust. EON's machines come up the road to the base, in step (it was ten parked cars until Dec 26: nobody knew what they meant) | Figures.machine, nine |
| Dawn5 | 3 | Red sky, smoke on the horizon | Same place, three smoke columns |
| Dawn6 | 3 | Hardly any sunrise. Red lights along the ridge | Same place, a row of small neon parts |
| News1 | 3.5 | A wall of screens, the same face on each | The map wall as a 4 by 3 grid |
| News2 | 3.5 | A row of phones, all ringing | One phone model, five copies |
| News3, News4, News5 | 4 | Locks, the dark city, the machines | The three kept scenes from "EON takes another piece" |
| DeadPOWER to DeadSILOS | 3.5 | What it did to the world outside | The camera moves in on the big wall while `WallScenes` plays that system's film |
| Calm1 | 3.5 | One of the crew under the map | The hall |
| Calm2 | 3.5 | The radio desk, two of six lights out | Six small lamps on a desk |
| Calm3 | 3.5 | The empty road, tire tracks | The road to the plant |
| Calm4 | 3.5 | The map, one dot turns red | The map wall |
| Wall | 2.5 | The five systems light up one by one: lit, amber if weak, dark if dead | The map wall. In every night, so make it first |
| Held1 | 4 | The command table, warm light, one cup | The crew copies from the endings |
| Held2 | 4 | Two of the crew on the roof, stars, a few far cities | The roof, by the dish |
| Held3 | 4 | Loading the truck, garage half open | The garage |
| Lost1 | 3 | Two flashlights, a broom, glass on the floor | The hall, lamps off |
| Lost2 | 3 | Planks over the garage door | The garage door from inside |
| Lullaby1, Lullaby2 | 2.5 | The hall at night with nobody in it, the eye on the wall half open | `Defeat`'s eye, lids halfway |

All 27 are built. Their framing was checked with a rough drawing of boxes and camera angles, so shapes and positions are about right, and light, color and brightness are guesses. Change a camera or a light in the picture's own block. The skies are in one table, `DayKit.SKIES`.

### The sky

`DaySky.luau` asks `Days.hour(day, done)` for the time outside: morning for about a third of the round, dusk near the end of phase 3, dark in phase 4 and the last wave. Between days, in the finale, the launch and every story scene it is the night the game always had, so the sunrise in SHUT DOWN is still the first real morning. It never runs backwards.

The look at each hour is the `KEYS` table: sun, haze, and how far the picture opens up outside (`Lights.luau` asks for that one). The hall itself keeps its night light. Look through the garage door and from the roof at about 7, 12, 17 and 19 o'clock before you keep the numbers. `DaySky.ENABLED = false` turns it all off.

### Words that were changed

The old notes counted days from the night EON turned, which would clash with DAY 2 on the screen, so they count nights now ("NIGHT 5", "THE FIRST NIGHT") in `Story.luau` and `Doors.luau`. EON says "Not today." at a door, its false reports say "The base has lost 2 days so far.", the record screen says DAILY ORDERS, and the box at the top says "DAY 2 · HELD 1/4" in place of "WON 1 OF 4". `Sounds.luau` and `EonLines.luau` lost "tonight" and "yesterday" where they no longer fit.

Read through and left alone, because they still work: the opening (it was rewritten later that day, see "What has happened" in `Story.luau`), all the storyline endings, Halloran's calls, the found letters and voice messages that say "tonight" about their own night, `Case.luau`'s day and night logs, the briefing, and the doors' other lines.

## The recordings

All from Roblox's own library. Chosen from what the library says about each. Nobody has heard them in the game, so the volumes in `SceneCues.SOUNDS` are guesses to tune in CC7.

| Sound | Library file | Id |
|---|---|---|
| air release | Medium Pressure Air Release 4 | 9116495977 |
| bolt | Prison Door 2 | 9117911726 |
| boots on metal | Metal Impact 9 | 9116669528 |
| car door | 2007 Dodge Charger Passenger Side Door 7 | 9113022904 |
| cheering | Bar Crowd Yelling 1 | 9113273657 |
| compressor | Old Ice Machine 2 | 9112840423 |
| deep boom | Deep Hits Big Reverberant Booms 1 | 9125484526 |
| deep thump | Boom Impact Deep Distant Thumping Hits | 9125404340 |
| desert wind | Desert Wind Whistley Light Gusts 2 | 9114057128 |
| door hit | Dumpster Impact 1 | 9114205783 |
| far laughter | Party Walla 1 | 9112842046 |
| far siren | Air Raid Siren Old Fashioned 1 | 9113073742 |
| heavy switch | Switch Impact On Flip Up Large Metal 2 | 9119727134 |
| jets overhead | Atmosphere Formation 2 | 9113201092 |
| longer power-down | Power Down 2 | 9117872810 |
| machine footstep | Robot Footsteps On Concrete | 9118250959 |
| match | Wood Matches 4 | 9120930385 |
| metal snap | Metal Impacts 7 | 9116699396 |
| morning birds | Morning Birds 1 | 9112831284 |
| motor | Motor Whir Floor Raising Lowering 2 | 9116982942 |
| Night Search (b) | Night Search b | 9043585893 |
| phone | German Phone Rings Constant Ringing 5 | 9114566172 |
| power-down | Power Down 6 | 9117873165 |
| rocket engines, and the missiles | Spaceship Interior Rocket Engine Constant 2 | 9119413402 |
| room fan | Volkswagen Rabbit 2 | 9120449900 |
| Salvation Is In the Fight (B) | Salvation Is In the Fight B | 9044582534 |
| slam | Prison Door 1 | 9117911872 |
| small fan starting | Dvd Play Motor Spin Up And Continuous 2 | 9114217046 |
| solo cello | Hope Springs Eternal solo cello | 1836716162 |
| straining metal | Robot Arm Large Metal Creaks 7 | 9118199054 |
| switches | Toggle Switch Metal Industrial Equipment 14 | 9120094547 |
| The Missing (c) | The Missing c | 9043586295 |
| water | Waterfall Background Water Roar 2 | 9120549625 |
| You Were Born for This (A) | You Were Born for This A | 1837823897 |

The machines' steps use four takes (9118250959, 9118249853, 9118248886, 9118250616). Each is one second long and may hold more than one step: if it sounds messy, lower `cut` on `Machines`.

Missing: people breathing and seat belts in the rocket (the shot has the fan and switches instead).
