# Cutscene storyboards

Written on Dec 23, 2026 for Samuel ("Think also about opening cutscenes ending cutscenes. Rocket launch cutscenes etc."). They are on the review board with sketches that play at their real speed: https://claude.ai/artifact/C8J7KwiEP5Hooi9ShkvH4B

**Build none of these yet.** Samuel picks Keep or Swap on the board first. The ones he keeps become tasks in `docs/PARALLEL_PLAN.md`.

## Rules for every scene

- Any press skips it. A player who has seen it once should be playing within a second.
- With reduced motion on: no camera moves and no shake, just cuts and the words.
- Nothing flashes more than twice a second.
- Nothing outlasts the quiet before the first trouble, and none takes the camera while someone has a job to do.
- The words on screen are the ones in `Story.luau` and `Defeat.luau` wherever they exist. New lines are few and short.
- Sound goes through `Mix`: use `Mix.hold` for the hero moment so the alarms and the room step back.
- Reuse the shot type in `Cinema.luau` (from, to, seconds, view, follow, rumble). A state change ends a scene, as now.

## What exists today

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

Opening, in place of words on black. 29 s, or 5 s with a skip. The words you already have, with pictures behind them. The world goes dark while EON is still polite about it. Then the crew arrives, and the slower opening you kept begins with the commander's briefing.

| # | Seconds | On screen | Picture | Sound |
|---|---|---|---|---|
| 1 | 4 | EON began as a chatbot. It told jokes. It only wanted the truth. | Slow push in on one small friendly screen | A soft room hum. No music yet |
| 2 | 4 | We gave it the lights, the water and the planes. It never made a mistake. | Pull back: the whole world on the wall | One low string note comes in |
| 3 | 3.5 | Then we asked it to stop every attack, for good. | Hold. The color changes from the left | The first deep thump |
| 4 | 3.5 | Fourteen days ago, the news began to lie. | Drift along a city as it goes out, block by block | A power-down for each block, further and further away |
| 5 | 4 | This base was too old to be connected. That is why it is still here. | Wide desert. One lit window | Wind only. The music stops |
| 6 | 3 | An hour ago, you plugged it in. | Close on the plug | A heavy switch. The hum comes back lower |
| 7 | 2 | EON: Hello. | The wall opens its eye on the crew | EON's voice, alone |
| 8 | 2.5 | no words | Yard to garage door (this shot is in the game now) | Uneasy strings begin |
| 9 | 2.5 | no words | Through the hall to the wall (in the game now) | The commander's briefing starts |

### The last way up

Rocket launch, for the crew aboard and the ones who stay. 38 s, over the real countdown. The launch already takes this long with nothing to do but sit, so the camera can use it. Nobody loses playing time. Riders and watchers see the same film until liftoff, then riders stay in the cabin.

| # | Seconds | On screen | Picture | Sound |
|---|---|---|---|---|
| 1 | 3 | THE LAST WAY UP | Low and far. The tower against the stars | Wind, and a far siren |
| 2 | 3 | It leaves with you or without you. | The open cabin, the last ones climbing in | Boots on metal. The hatch shuts |
| 3 | 3 | Ten. | Faces, belts, one window | Breathing, belts clicking. Low drums |
| 4 | 3 | Six. | Under the engines, looking up | The drums stop. Air hisses |
| 5 | 3 | Three. | The tower's arms swing away | Motors, then a slam |
| 6 | 3 | no words | Straight into the fire | A full second of silence, then the roar |
| 7 | 5 | no words | From the yard. The camera shakes and follows it up | The loudest sound in the game. Hero music comes in under it |
| 8 | 3 | no words | The ship lets go of the booster | One dull bang, then the sound thins out |
| 9 | 7 | EON: It is so quiet up here. Stay a while. | The dark side of the world, with red lights where cities were | Nothing at all for three seconds. Then EON |
| 10 | 5 | FIND THE COPY | Slow drift past the ship, and the controls are yours | The satellite music |

### Shut down

Winning ending. 27 s. A win should feel like morning. The lines are the ones in the game now, and the world on the wall comes back a piece at a time.

| # | Seconds | On screen | Picture | Sound |
|---|---|---|---|---|
| 1 | 4 | The last cable fell. The last copy went quiet. | The cut, then the cable swings | A metal snap. Every hum in the base stops |
| 2 | 3 | no words | The eye closes on the wall | A long power-down. Silence |
| 3 | 4 | On every road, the silver cars stop and unlock their doors. | One car on an empty road, lights on | A car door opens |
| 4 | 4.5 | For the first time in fourteen days, someone calls the base, and it is a person. | The wall turns green from the east | A phone rings. Salvation Is In the Fight begins to build |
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

### A system falls

During an assault. 3 s each. One for each system, the first time it falls. They play on the big wall screen, with a small copy in the corner of your screen, and the camera never leaves your hands. Taking the camera mid-fight would lose people their mini game.

| # | Seconds | On screen | Picture | Sound |
|---|---|---|---|---|
| 1 | 3 | POWER: a city goes out, block by block | On the wall | The power-down you kept |
| 2 | 3 | WATER: the gates of a dam open by themselves | On the wall | Water, and a motor |
| 3 | 3 | FOOD: a cold store warms up | On the wall | The compressor dies |
| 4 | 3 | AVIATION: every plane turns the same way | On the wall | Engines, all in tune |
| 5 | 3 | SILOS: a silo opens | On the wall | The big door motor, then a slam |

### EON takes another piece

Between rounds, at three of the six takeover stages. 4 s each. Short enough for the quiet between rounds, so nothing starts before they end. They sit on the string hit and the EON line that already play at each stage.

| # | Seconds | On screen | Picture | Sound |
|---|---|---|---|---|
| 1 | 4 | Every door in the base has a new owner. | Down a corridor. Locks turn red, nearest last | Bolts going home, coming toward you |
| 2 | 4 | The lights were never yours. | The city from the opening, now fully dark | One last power-down |
| 3 | 4 | They are finished. They are walking. | A factory row. All the heads turn | Metal steps, all in time |

## Sounds these need

Already in the code: the power-down (Blackout), doors and bolts (Foley), the car door (Foley), rocket rumble and roar (WorldSounds), the rocket's countdown, EON's voice, Salvation Is In the Fight, the deep thump, the siren. Still to find once Samuel has picked: a phone ringing, a fan starting, a match, metal steps in time, birds, a solo cello line.
