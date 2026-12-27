# Playtest notes

Written by Claude Code on the Mac, for the cloud side. Works, broken, or a number to change.

## For version 62: the field in THE LAST WAR (Dec 27)

- The missiles of the defeat film go up out of the real silos (mouth, open doors, vents, beacon, cabinet), behind the real fence, with rocks and rounded hills. They are copies of what already stands in the game, nothing new was uploaded; where a model is missing the old plain shapes come (`dressed` in LastWar.luau). Watched in Studio.
- Measured on the Mac over a whole third day: 60 frames a second, 47 at the lowest in a full wave with the giant or the Overseer, once it had loaded.

## For version 61: a spy no longer buys a quiet day (Dec 27)

- Two whole days and an ending were run in Studio with somebody who does nothing: no errors, 60 frames a second, memory steady.
- EON's spy drone never leaves by itself, and while it hung over the yard no wave, no siege and no alarm began: not shooting it was worth the rest of the day. It holds nothing back now (`Hazards.pressing`). A fire that nobody put out kept the waves away for good as well: after half a minute only a raid, the giant or bombers still hold one back. Any other trouble that stays keeps the consoles quiet for half a minute at most (`HordeRules.isClose`).
- The giant only came while both white guards stood, and one is mostly down after the first wave: in four days run here it never came. It comes without them now, and a fire holds it back for half a minute at most.
- A call from command that nobody takes ends when its time is up during a wave too. It went on ringing with its clock at nothing until the wave was over.
- "They are away." was said twice when the missiles went up.
- Markers at the top keep off the CREW button.

## For version 60: the garage door in an attack, the XP card (Dec 27)

- The crew starts the day five studs behind the garage door, and the door went up for anybody within seven: whoever stood at the start held it open, and the walkers' shoulder guns shot them through it from the yard. While walkers or a wave are about it opens only for who walks to it or stands in it (`DoorRules.isWanted`). A raid counts as well as a wave now (`GarageDoor.warn`).
- The XP card stands above the title of the last screen; it lay over it.
- Seen in Studio for the first time: things in the inventory change places, by dragging and with two number keys. Not yet: that it is remembered in the next session.
- Please watch: whether the door is quick enough for somebody running home.

## For version 59: fire in the launch films (Dec 27)

- The missiles in THE LAST WAR and the rocket in THE LAST WAY UP stood on solid glowing shapes. They have real fire now (`FireLook.jet`). Both films were watched in Studio.
- To see them: Workspace HuntNight = true. HuntSkip = "Launched" ends the night with the missiles; HuntSilo = "Shut" keeps them down, and a seat in the rocket shows its film.

## For version 58: the last orders off the screen (Dec 27)

- The comms mission (Dead air), Breakers, Lockout, Abort and command's lines at the hideouts say how things stand and no longer what to do. A test in `deadair.spec` fails if a Dead air line starts with an order.
- Please watch: whether a new crew finds out by itself that the dish has to be turned, and that both keys are held together.

## For version 57: war machines beside the roads (Dec 27)

- Out driving in the south with no strike on, what waits by the road can be a Tracker, Breacher or Longshot in place of the walkers: never the first lot of a day, and a bit under half of those after it (`RoadWalkerRules.hasWar`). It sees 170 studs, keeps near its place, and is gone once nobody is within 420.
- Test switch: HuntRoadWar = "Tracker" with HuntChase = true.
- Measured in Studio on the Mac: a wave of five with four war machines more, 46 frames a second with the rifle in hand and 47 without, so the exact shots of 54 cost next to nothing.

## For version 56: fewer orders on the screen (Dec 27)

- Gone: what to do with a thing, at its pickup prompt and beside the item bar; "Hold both keys together".
- What command says about a hiding place's trail and its locks is a clue now, not an order (`PlugNames.TRAIL_TIPS`, `WAY_TIPS`). To look at: whether a crew still gets behind the bolts, the hook and the heavy door by itself.

## For version 55: war machines on guard in the country (Dec 27)

- A Tracker, Breacher, Longshot or Crusher stands guard at EON's second mast of day 1 and at every mast from day 2, in place of one walker (`War.guard`, `OutpostRules.hasWar`). It waits until somebody is within 90 studs of the mast or shoots at any of them; then all of them come. It keeps within about 95 studs of the mast, goes back when nobody is left, and is as hurt as it was when they return. Such a mast gives two dots for the trace instead of one.
- Test switches: HuntPost = 1 to 6, HuntPostWar = "Tracker" and so on.

## For version 54: rejoin, no aim assist, armor on every walker, one fire everywhere

- REJOIN SQUAD (Samuel, Dec 27): whoever drops out of a game finds a green button at the top of the menu when they open Rogue again, for as long as somebody else of that crew is still playing. Not after leaving by the button, and not alone: an empty server closes and its game is gone. Their place is kept for 5 minutes. Who was down when they dropped out comes back down, where they lay, and the ammo is what it was.
- The ordinary walkers have armor too: a shot in the chest, a limb or the head counts half. Waist, elbows and knees count in full, and the gun and the eye as before. The large ones got the same joints. Runners carry none. Explosions, cars and our own bots do what they did.
- No aim assist (Samuel, Dec 27), for the guns, the roof turret and the crew drone, on every kind of input: a shot goes where it points and counts only for the piece of the machine it touches. Before, a mouse had 1.3 degrees, a gamepad 5, a thumb 7, a thumb at the wheel 32, and an ordinary walker was a ball of 3.2 studs.
- The rocket on its pad and in the launch film burns with the new fire. Those were the last two with the old one.

## For version 53: the Overseer (Dec 27)

- The last of the ten, and the biggest that walks: about 17 studs. With the fifth wave of day 1, later with about every other wave from the third (day 2) or the second (day 3 on), on top of the others.
- While it stands the others rest 35 % less and turn their guns 25 % faster. Their warnings stay as long as they were. When it goes down they stand there for 3 s.
- Four shells, 22 harm in the middle and 8 studs wide: they knock people down, so one volley must not kill. Under it: its foot, 50 harm within 13 studs, 0.85 s after it lifts it.
- At half its health it calls one Drop Gun, three for a crew of twelve, each at 60 %.

## For version 52: Sapper, Blackout, Drop Gun (Dec 27)

- A Drop Gun comes with the second wave of day 1, a Sapper with the third, a Blackout with the fourth. All nine are met in five waves.
- Sapper: circles at 25 studs and throws two mines (more with a crew) around where you will be, never on you. They arm after 0.9 s, blow half a second after somebody is within 5.5 studs, and a shot sets them off. Next to a machine that costs it 9 hits. Its racks go up when it goes down.
- Blackout: stays 22 to 36 studs back. Every six seconds or so a pulse: lights and roof guns out for 7 s, up to 30 harm within 55 studs in the open. Its generator, on its back, is the soft place.
- Drop Gun: falls for 1.9 s, 13 to 21 studs from somebody, 60 harm to whoever is under it. Shut it takes 4 % of a shot. Open it fires 3 s and cools 2.4 s.

## For version 51: twelve players, and playing with strangers (Dec 27)

- `Crews.MOST` is 12. Every list by crew size goes to 12 (`tests_pure/crew_scale.spec.luau` wants twelve to be harder than eight for every enemy). Eight faces, so some are there twice, in other clothes.
- FIND A CREW in the menu (`server/Lobby.luau`, "FOR ANYBODY"): the fullest open crew here, then open crews and open games on other servers (memory store "OpenCrews"), else your own crew is opened.
- The menu with a crew of twelve was looked at in Studio, with pretend players. Its camera used to go through the garage door from about nine on.
- Not checked: moving between real servers, twelve real players, how a day with twelve feels. Films show eight people, the watcher always among them.
- Server size of the place is 24 since Dec 27: menus with several crews, games are held to 12 in code.
- Two real clients in Studio: 21 of 21 (`NewParts`), a helper gets somebody up under attack, two shooters beat the second wave with a Scorcher in 63 s. Studio hung once closing the test place after it.

## For version 50 (Dec 26)

- Three more war machines: Scorcher (flamethrower), Volley (rocket launcher), Crusher (giant).
- Shields stop bullets, armor takes most of them. One rifle magazine on a Breacher: chest armor -26 %, knee joint -64 %, shield -2.5 %.
- Real-looking fire (shared/FireLook.luau), a straight flame, modeled rockets with fire and smoke.
- Guns point where they shoot. Longshot, Tracker, Scorcher: 0.00 studs off. EON's walkers: 0.0 degrees sideways once locked on. Helicopter: about 1 to 2 degrees, 4 to 7 on the first round of a burst. Our own robots turn the gun first (mean 4.4 degrees, now and then one is caught turning).
- Five war machines and walkers in a wave: 58 fps on the Mac.
- Test trap: HuntHorde = 3 at the start kills an idle player before 28 s and the day is lost. Raise the health as soon as the character is there.
- Not checked: two players with these machines, new fire inside the base and on cars seen close up.

## For version 49: the first three war machines (Dec 26)

- One comes with each wave: on day 1 a Breacher, a Tracker, then a Longshot; later days in any order. Rules in `shared/WarRules.luau`, `server/War.luau`, drawn by `client/WarMachines.luau`, models from `assets/warmachines`.
- Breacher: shield up, lowers it to charge. Hits 55. Stays outside. Longshot: red line, then a rail shot, 75. Break the line behind a wall. Tracker: two rotary guns sweep over you, about 80 for somebody who stands still through all of it.
- Alone they take 75, 50 and 75 hits; a crew more, and 10 more each day. A good aim is worth a quarter more, no more than that.
- Seen in Studio alone: all three walk, warn, attack and rest; one rifle magazine took 46 % off a Tracker; 60 frames a second with three of them. Not measured: whole waves with them and two clients.

### The crew's size (Samuel, Dec 26: "Make sure every ai bot scales properly with more people")

`shared/CrewScale.luau` says how much more a machine takes for each player, one to eight. Before, most kinds changed at two and at five people and never again. Now walkers, large ones, war machines, relays, masts, guard drones, raids, prowlers and hideout waves go on up to eight, and a wave for a big crew comes faster, not only longer. The helicopter and the siege gun did so already. `tests_pure/crew_scale.spec.luau` checks each kind. Never played with more than two.

## For version 48: inventory and roof guns (Dec 26)

- Sidearm 1, rifle 2, flashlight 3. A player can move anything: drag a slot onto another (thumb, or pointer with Left Alt), or hold its number and press another. The empty slots show meanwhile. Saved for the player (`belt` in SaveStore). Seen in Studio: hold 1, press 5.
- The big gun on the roof (`RoofGun`) had no way to use it: it only fired by itself when AVIATION was beaten. Now it can be used like the two at the edge: all the way round, nearly straight up, range 340, 5 a hit. It cannot point down into the yard. Seen in Studio: a drone fell to three hits.
- All three refused, without a word, somebody with an extinguisher or a load in the hands. Now that goes away first.
- The charge bar of the extinguisher, and its button on a phone, also showed behind a gun on the roof. Gone.
- Waves 1 and 2 have two and one more hunters for crews. Not measured with two clients yet.

## For version 47: waves measured with two real clients (Dec 26)

`ExecuteMultiplayerTestAsync(2, "Waves")` and `"Waves used"` (`tests_play/WavesServer.server.luau`): one with the rifle in the yard, one at the roof gun, nobody ever dies, no alarms.

| Wave | Good pair | Used-to-it pair | Lost by the one below (used to it) |
|---|---|---|---|
| 1 | 17 s | 20 s | 0 |
| 2 | 26 s | 34 s | 42 |
| 3 | 76 s | 109 s, not beaten | 2576 |
| 4 | 77 s | 109 s, not beaten | 2526 |
| 5 | not tried | 109 s, not beaten | 2524 |

- The good pair was measured with alarms going on that nobody answered.
- With somebody in the yard the machines go for them. They tore 0 to 1 % off the base in a whole wave. **So the table for 46 below is wrong where it says that tearing beats a crew**: the simulation lets every breaker tear. The lower cap does no harm, but it is not what decides a day. Do not trust the win rates of `PUSH=1` before the simulation knows this.
- What did take the base from 100 to 0 in waves 4 and 5: fires that the bombers of wave 3 had started. Nobody put them out. Each flame costs 0.22 % a second, and they spread every 7 seconds.
- Gone from the screen: "The code book is on the table.", the tips on guns, and the keys beside the item bar on PC.

## For version 46: a crew has a chance (Dec 26)

`PUSH=1 ROGUE_WIDE=1 lune run tools/simulate_hunt <crew> games` now has the real toughness (54 hits for one wave machine alone, 40 for a crew), the rifle, its ammunition and both roof guns. It showed that good players alone win 13 to 56 % of whole games, and any crew of two to five almost none: a wave took up to 40 % of the base from everybody, and only somebody alone is spared while out. Now a wave takes 20 to 24 % at most from a crew (`HordeRules.HARM_MOST`). Good crews win some 10 to 75 % by how they play, used-to-it ones 0 to 3 %, new ones none. Alone nothing changed. The players are guesses, hit rates too, and for six to eight the model is no use. To try with real people.

## For version 45: the helicopter fights back (Dec 26)

Seen in Studio with version 44, somebody standing still in the open with the aim of a machine:

- It breaks off as meant, to 125 studs and back, and goes down after some 160 hits.
- With its lamp shot out it hung 19 studs off for twenty seconds and did nothing: it went by noise alone, and they had no rounds left. Now whoever is on foot in the open within 32 studs is seen after 3 seconds (`HeliRules.EYES`). A roof and trees still hide.
- Machines mend themselves ("Do bots have slow regen? they probably need it"): 8 seconds without a hit, then 1.5 % a second for walkers, 1 % for the helicopter and never beyond the fifth it is in. A gun, lamp, engine or tail stays broken. A ram costs 55 % ("it can just do 55% damage and heal can be slow"): twice within some 15 seconds is the end. Drones and the siege machine do not mend.
- The whole fight cost them 34 health. A round now does 26 to a person and not 12, so the third burst kills somebody alone who does not move.

Also in 45, all from Samuel (Dec 26):

- Nobody of the crew stands in the films of a lost day ("IT GOT THROUGH") and of the fallen base any more: an empty hall, and then the machines.
- Hand to hand (`shared/DuelRules.luau`): one of ours and one of EON's lock arms, shove for 2.4 seconds, and one slams the other away. The loser is down a moment and has lost health. Seen: one thrown over the concrete barrier in front of the garage.
- Machines are solid: nobody walks through them. Runners are faster than people (about 28 studs a second against 24). Heavy ones are 1.4 times as tall.
- A blow knocks a person down limp for 1.25 seconds, then up again, and not twice within 4 seconds. Not in a seat. Seen: flat on the asphalt with machines standing over you.
- The new joke at the opening, 10.5 seconds, and the last line above the subtitle.
- ROGUE with its glitch everywhere the name stands, eight different outfits, guns at the shoulder, the helicopter's gun turns to what it shoots at, nine machines march over the bridge on the third morning, a click under every menu button.
- Not seen: two real players in it, a whole day at the new difficulty, the click by ear (the Mac is muted).

## For version 44: hard to take down, and weight in the cars (Dec 26)

Samuel, playing 43: "Heli was too easy to take down", "Every single AI should be hard to take down", "Make sure the large ai bot is really hard to take down", "Current death animation, the player falls through the map", "Is there any way to make the driving mechanics feel a little bit more realistic?"

| | Before | Now |
|---|---|---|
| Helicopter, one person / each more | 48 / 12 | 210 / 90: six magazines ("Heli needs to be more like 6 mags") |
| Its engine, tail, lamp | 12, 20, 6 | 36, 140, 14 |
| A walker, alone / 2 to 4 / more | 20 / 27 / 34 | 30 / 40 / 50, and 7 more a day |
| The large walker | 1.6 times that, half through its plates | 5 times, 0.4 through its plates. A car takes 12 % and not half |
| The siege machine, plate and vent (three of each) | 16, 13 | 45, 38 |
| Guard drones, alone / 3 and more | 9 / 12 | 18 / 24 |
| Bombers, spy, jammer, courier, chasers | 8, 5, 2, 2, 2 to 3 | 12, 9, 5, 5, 4 to 6 (16 for a bomber left one person no time) |

A rifle hit is 1.15, thirty to a magazine, 180 carried.

- Each time a fifth of the helicopter is gone it breaks off for 3 seconds, to a side or right over people's heads (`HeliRules.DUCKS`).
- One guard at each mast has a gun that reaches 115 studs, further than the mast can be shot from. At a car it aims where the car will be (`NestRules.lead`). Seen in Studio: a car that held its turn was hit, one that sped off was missed.
- Dying: Roblox switches a character's joints off now, so the body fell to pieces through the ground. `shared/HoldTogether.luau` keeps them on. The eyes stay above the body. Both seen in Studio.
- Cars: the nose runs wide with the foot down and tucks in off the gas, the wheel is slower at speed, more lean, and in the grass less grip, speed and brakes, and shaking (`CarRide.luau`, `client/Underwheel.luau`). Jumps are as long as before.
- Not seen: the helicopter breaking off, how long the siege machine now lasts, a whole day with these numbers.

## For version 43: EON's masts in the open country (Dec 26)

- Two a day, at two of six places beside the southern roads (`shared/OutpostRules.luau`, `server/Outposts.luau`, off switch `Config.Outposts`). The first goes up 20 to 40 seconds into the day, the second after 130 to 190. A red line over each can be seen from far off.
- Two guards on day 1, more later and with more people, a heavy one from day 2. They stand still until somebody is within 60 studs or shoots; then all of them come. At half, two runners come as well. 45 shots bring the mast down, from no further than 90 studs.
- A mast down: one dot on the trace, and EON's next alarm rings 12 seconds later.
- Seen in Studio: the mast by the long straight, both guards coming, the runners, the mast falling. Test switch HuntPost = 1 to 6. All six places seen in Studio. Not seen: a fight from the car, and whether the trip is worth the time away from the base.

## For version 42: machines on the road with no hunt on (Dec 26)

- Whoever is out driving meets walkers now and then, hunt or not: the first after 15 to 35 seconds, then 35 to 75 seconds between them. They are put down at least 210 studs off. `RoadWalkers.roam`, `Sortie.prowl`. Seen in Studio once, on the southern road with the four-door and the helicopter.

- Passengers fire the rifle, if they carry one with rounds left; else the sidearm. A driver alone still has the sidearm in one hand. Seen in Studio from the four-door's front passenger seat, against the helicopter. Not seen: from the back seats, or with a second player driving.

## For version 41: vehicles look hurt (Dec 26)

- The army truck and the town's vehicles: soot from 80 of hull, sparks with every hit, door windows gone under 55, all windows under 25, lamps flicker under 40 and are dead at 0, fire on the hood under 22. Repaired, all of it is back. `client/VehicleHurt.luau`. Seen in Studio on all five. The roadster keeps its own.

## For version 40: rounder town vehicles (Dec 26)

- Interceptor, scout and carrier rebuilt with soft shapes, and a bronze four-door with four seats (kind "Warden") in place of the canopy car. `assets/patrol2`, asset 107739198237893, key RoguePatrol.
- Seen in Studio: all four from outside, doors (the back ones too), somebody in the driver's seat of each, carrier and four-door driven at 60 fps, the helicopter after the four-door. Where EON's core stands on each was checked with a block of its size, not with the core.
- At the four-door the front seats are offered first, a back seat once the front one on that side is taken.
- `client/SeatFit.luau` keeps the arms in, or elbows come through the doors. The carrier driver's boot still shows a little above the front wheel.
- Not seen: four real people in one.

## For version 39: open country, and machines that hunt people (Dec 26)

- The map goes on in the south: long roads and a highway loop.
- The helicopter hunts anybody away from the base (more than 130 studs), hunt or no hunt, and never comes to the base. Shot down it stays down for the day. On foot and in a car seen in Studio.
- Every machine goes for people. A vehicle is hit only with somebody in it (`server/Ride.luau`), its plates take it first; empty ones are left alone, sticky bombs excepted.
- Any vehicle opens the hunt and can carry the core.
- Not seen: walkers on the new roads.

## For version 38: rifle, ammo, bridges, stairs, the way there (Dec 26)

- Rifle in the inventory (3). Ammo is limited: 80 and 150, filled at the armory in the hall with one press. Seen in Studio.
- Health top right, the vehicle's under it while inside. The red at the edges follows the player's health.
- One machine alone needs about 5 seconds for somebody who stands still (tested with the pretend Roblox); a group is faster.
- All three river crossings have a bridge. In about 3 of 10 strikes EON blows one up some 90 studs in front of a driver, the ramps come up, and every vehicle can jump the gap. Never with somebody on it. Seen in Studio with the truck. Test switch HuntBlow (true: down from the start, false: never, a number: the chance).
- Stairs from the hall to the roof in place of the ladder; walked in 10 s.
- When an alarm goes off, small arrows of light on the floor lead there, downstairs too. Seen in Studio.
- Day 2 opens in several ways; a siege seen once.
- A console that was hacked says RESTARTING for 25 s before NORMAL. Not seen in Studio, only tested.
- First film: the map all blue, then red sweeps over it. The last dot of the takeover ending is in the US.
- The screens say EON, not HUNTING EON.

## For version 37: the town's vehicles can be driven (Dec 26)

- Ten parked vehicles in Hollis: interceptor, scout truck, troop carrier (four more on the benches). The six-wheeled rover with the canopy is out (Samuel, Dec 26: "just looks bad"). `assets/patrol`, `server/TownCars.luau`; run by the army truck's code (`Truck.add`, `TruckRide.SHAPES`).
- Own pace and engine each: interceptor 108 and a deep electric whine, scout 82 diesel, carrier 64 slow heavy diesel.
- They and the army truck (60, was 52) drive on the roadster's engine now (`CarRide.HANDLING`): slides, lean, jumps, landings and its camera, without boost or hover. They break fences as it does.
- Seen in Studio: getting in, doors, seats, driving, sound and getting out for the interceptor and the carrier; how people fit. Not seen: scout driven, two real people in one, the river with one.
- Leaning on something, the driver can get out now (the truck too).
- They knock machines down as the roadster does, and lose pace by it. They take no damage.

## For version 37: the driver's gun on a pad and a phone (Dec 26)

- A driver alone can fire on a phone (FIRE above the pedals) and on a pad (Y, which was a second key for hover). Before, mouse only.
- Thumbs that drive cannot aim: it goes for what is nearest the middle of the view within 32 degrees, and 45 in 100 shots go past it (Gunplay.WHEEL_HELP, WHEEL_MISS). The marks sit on the target. Tested with the pretend Roblox only.

## Version 36: hitting machines with the car (Dec 26)

- A machine the car hits is thrown and lies there, gets up at half of what it can take, and is down for good the second time. One already shot to half goes down the first time. Seen in Studio at 70: floored, on its feet again after 3.5 s.
- It costs the car 4 of its hull, a heavy one 16; now at the base as well as on the road.
- Some get hold of the bonnet and pound. A hard brake threw one off after 0.6 s.
- A heavy one sometimes (4 in 10, at most every 20 s) takes the car and throws it over: 0.8 s in the air, one roll, and the driver can roll against it. Seen in Studio with the switch HuntToss.
- The roof turret has FIRE and LEAVE for thumbs; a thumb anywhere else only aims. Tested with the pretend Roblox only, not on a phone.
- Not seen in Studio: a heavy one's slowdown on the car, shooting one off the bonnet.
- Test switches on Workspace: HuntGrab, HuntToss (true or false).

## Dec 26: for version 35 (mac/machines, seen in Studio, alone, PC)
- A driver with nobody beside them fires the sidearm with the left mouse button: one shot in 0.36 s, no aiming down the sights, mouse and keyboard only. With a passenger, and in the truck, both hands stay on the wheel.
- In Studio with the button held and a script turning the view to the helicopter: 57 hits of 94 shots, down after about 38 s. A person aims worse, so longer. The car was mended every second, so nobody has seen who wins.
- The whole duel, car not mended, a scripted driver who never dodges and hits with 54 of 144: the car was dead after about 60 s, the helicopter had between 6 and 23 % left. Close, so the numbers stay.
- The drive in a dust storm: the helicopter is called off as the dust comes, the road can be read, 58 frames a second on the Mac.
- The view waits 2.4 s instead of 1.1 before it swings back while the gun is out.

## Dec 26: for version 34 (mac/machines, seen in Studio, alone, PC)
- The helicopter chased from behind: in a drive at 60 the driver never saw it. Now it flies ahead and to one side, aims and shoots from there, and the car's camera tips up to 13 degrees for it.
- In Studio, round the town at 60: on screen 45 % of the chase, and 6 of 11 bursts came from where the driver sees it. It still falls behind in the corners. Driven by a script, with the car mended every second, so not how much it hurts.
- At 100 it is on screen about a quarter of the time (pretend flights only).
- It hangs about 30 studs further off than before, so the street lamps the desk can flash reach 102 instead of 72.
- Calls for the table no longer cover a driver's screen. With a crew, those at home answer.

## Dec 26: for version 33 (mac/machines, seen in Studio, alone, PC)

- A power cut (7 to 14 s) with machines in the hall was black toward the back wall, and the gun and the torch cannot be held together. Now eyes get used to it within 2.5 s: still dark and red, but the floor, the desks and the machines can be made out. Back to normal with the power.
- Wave 3 through the broken door: they get to somebody at the back of the hall within about 24 s, and none got stuck on the way.

## Dec 26: for version 32 (mac/machines, seen in Studio, alone, PC)

- Machines at the front wall hammer on it with both fists, with sparks and the sound of it. Before, they stood with their arms down while the base lost health.
- Eight places along the wall, all at arm's length (z = 38.2). Before, six, two of them ten studs off the wall, and the seventh and eighth machine shared a place.

## Dec 26: for version 31 (mac/machines, two real clients in Studio)

- Getting somebody up in the middle of wave 2, with no machine shot before: at 5 s of holding the helper lost 137 health of 100. Now it takes 3 s: 124 in the 4.4 s from arriving to the other one standing, about 28 a second, so about 84 for the hold alone. Whoever is got up cannot be hurt for 2.5 s, and was still up 2 s later with 27 health.
- Two players: the garage door, getting up, the roof gun, a drop, two shooters against a wave, everybody down. 21 of 21.

## Dec 26: for version 30 (mac/machines, seen in Studio, alone, PC)

- Frame rate with a full fifth wave (16 machines): 59.6 a second, worst frame 28 ms. The quiet yard: 60.0 and 26 ms. Server step 0.3 ms. On this Mac only, not on a phone.
- The searchlight no longer draws a disc on the ground (it had hard edges). Red is less than half as bright, and each machine gives less red light in a crowd, so they can be told apart.
- A blow blurs the picture at most once in 3 seconds. Before, a crowd kept it blurred all the time.

## Dec 26: for version 29 (mac/machines, seen in Studio, alone, PC)

- Runners: from the second wave on every other hunter is a small one that comes bent over at 23 studs a second (people run at 24), hits half as hard and is down with half the shots. As many machines in a wave as before.
- Waves measured in Studio with a stand-in that stands in the yard and hits 3.5 times a second (a good player) or 1.4 (a new one), damage taken without ever dying. Good, wave 1: 28 s and 50 damage. Wave 2: 47 s, 176. Wave 3: 66 s, 1477, the door at 14. New, wave 1: 53 s, 900. Wave 2: not beaten, 3234. With runners, good: 26 s and 0, 54 s and 267, 70 s and 1388.

## Dec 26: for version 28 (mac/machines, seen in Studio, alone, PC)

- About one in ten felled machines leaves something lying for 24 seconds, and never more than twelve go without. Walk over it: a battery (guns hit twice as hard for 15 seconds), a power cell (the wave hangs limp for 6), a repair kit (the garage door whole, 6 percent of the base).
- The light of the helicopter on the ground fades out to its edge. It was a flat disc.
- In Studio, `require` from outside gives modules of its own, not the ones the game runs. Use `ServerStorage.Bridge` in the test place (tests_play/Bridge.server.luau). The check of version 27 made without it showed nothing; done again with it: of two shot at the wall one came, one worked on.

## Dec 26: for version 27 (mac/machines, seen in Studio, alone, PC)

- A machine at its work that is shot may drop it and come for whoever did it, for 7 to 15 seconds. Bold ones mostly do, wary ones seldom. Before, the ones at the door took every bullet and never turned round.
- From the second wave on the last two do not have to be looked for: they come for you, and faster.
- One that waits at the door steps up when a place is free. In 26 some stood just too far back for that.

## Dec 26: for version 26 (mac/machines, seen in Studio, alone, PC)

- At the garage door three machines stand abreast, each at a place of its own, and pound on it with one arm, the other, then both. The rest wait behind and step up when one falls. Before, they stood still inside one another.
- In the hall one machine goes to each computer. A computer takes 12 seconds (it was 7, when several stood at one).
- To try: is there time to save the hall once the door is down?
- Harder alone: the day is 45 seconds longer than a crew's (it was 90), the hard alarms give one second more (3 to 4), no extra breath once EON has a notch, and the machines in a wave take 1.8 times as much (1.4). Simulated day 1 for good players alone: about 71 in 100 (84 before). The simulation knows nothing of the door and the desks.
- The rotor disc is round, with a soft edge.

## Dec 25, night: for version 25 (mac/machines, seen in Studio, two clients, PC)

- Seen working: the garage door shuts, opens, is beaten in and falls; screens smashed; the car dented, wrecked and mended with the wrench; somebody down, helped up; the roof gun; everybody down ends the day; the helicopter over the yard, shooting.
- Fixed on the way: a body lay in different places on different screens, so nobody could be helped up. The helicopter's rounds went through the roof into the yard.
- To try with real people: is a wave with the door and the guns still hard enough for good players? Are the guns too strong? Is it clear that somebody is down? Not looked at: phones, sounds.

## Dec 25, afternoon: for version 20 (mac/machines, seen in Studio, alone, PC)

- **The crew's own drone.** On a stand right of the garage door. It takes off, flies, hits walkers and is hit back, falls when the battery is empty, and a new one stands there after 38 seconds. Not tried yet: against the helicopter, and one person driving while another flies. To try: is 85 seconds enough, and is the red line seen in time?
- **Lighter to draw.** The hall 41 to 51-57 pictures a second, the power room 42 to 50, the cooling hall 48 to 59, on the same Mac. The hall's lamps are spots now, one of them casts shadows, and the lights of rooms out of sight are out (`shared/LightRooms.luau`). To look for: a room that is dark when you look in from the next one. Phones not measured.

## Dec 24, evening: FUSES, SILOS and FOOD fight back (mac/machines-games, not seen in Studio)

Measured with `tools/simulate_games.luau`. At FUSES the two links at the amber box were always the answer, in two seconds. At SILOS and FOOD pressing everything won. Now (docs/HUNT_DAY.md, "The games") none of the three does past the first step or two. To try:

- FUSES, from `StrikeLevel` 2: is the weld seen in time, on a PC and on a phone? Is it clear that hitting steel brings the worm on?
- SILOS, from level 2: is the spark along the rail seen, and which cable it goes to?
- FOOD, from level 2: do the running letters say "read this one again"? Is it clear that a second press lets a row go?

## Dec 24, afternoon: the big base, played on in Studio (mac/bigger-base 4235aaa, alone, PC)

Version 14 may have the bigger base and the harder mini games (Samuel, Dec 24: "Yes"), once the combined version has been played.

Works:
- All six consoles open with E where the big base has them. POWER, WATER and SILOS alarms were raised with the `Strike` attribute; FUSES and RELAY came by themselves. (`Strike` = "Isolate" or "Firewall" raises them at COOLANT and FOOD, not where the hunting day does.)
- A strike at the PLANT and home again: in the car with E, out with G, guards shot, a plug out, the core lifted, loaded and driven home over the jump with W. The plug stayed out, the day went on, 60 fps, no errors.
- The pole, from the control room to the power house, about two seconds.

Helped by script: the trace set to full, health raised, the car put on the road and the player put beside things. The shots were sent by script through the game's own checks, not aimed by hand.

Fixed: the ladder. With W held you came off the top and walked straight back down the opening. Now you wait at its edge until you let go or turn.

To look at:
- In front of HANDS, holding E pulled EYES. The camera had been placed by script, so it may not happen by hand.
- From the road at x 292 the drive home took three and a half seconds, with one drone. The core went from 100 to 82, most of it before the car moved.

Not played: getting off the pole at the hall, two players, phone, sound, a whole day.

## Dec 23, 2026: the build with `cloud/cyber-systems` merged in

**Muted Mac:** nothing below has been judged by ear. The sound checks wait for Samuel.

### HANDOFF list

| # | Item | Result |
|---|---|---|
| 1 | It starts | Works. No script errors, solo. |
| 2 | One assault | Works. The music and alarms run, strikes are won and lost. |
| 3 | Nothing piles up | Needs ears. |
| 4 | The takeover builds | Not checked yet. |
| 5 | Weak systems | Not checked in play yet. See "What a loss does now". |
| 6 | Mini games | Radar, Swipe, Logs, Patch, Isolate and Manifest open, fit and read well in a narrow view. Flood and Backup not opened yet. None on a phone size yet. |
| 7 | Doors, cars, prying, smashing | Not checked yet. |

### Broken, yours

- **An audio asset does not load:** `73065524581423`, "No asset content representation", again and again.
- **Sounds are rate limited at the start:** "Failed to load sound: Rate limited by the client". Loading fewer at once, or the most needed first, would help.

### Worth changing, yours

- **Stolen login and Zero day:** the award card at the end of a round can sit over the panel's title and goal line. That card is mine, so I will move it. No change needed from you.

### What changed on my side that you may notice

- **What a loss does now (Samuel asked):** a system EON still holds when an assault ends stays dead. It is added to the round's `Broken` list, and stays there until somebody holds the restart prompt at that desk for 6 seconds (`Outage.luau`). Its light, screens and machine are off. `Crisis.stop` can stay as it is. A bed or a noise for a dead system would fit well: read `Broken`, as you do `Owned`.
- **The case (the address hunt) only runs with 3 or more players** (`Config.CaseMinPlayers`). Alone or in pairs every round is an assault.
- **The table's button** says FREEZE EON and how long, not an address.
- **`Countdown.luau`:** in the last 8 seconds before anything lands, the lights sink and the edges close in, in beats that get faster (0.95 s down to 0.3 s). It has no sound of its own. A heartbeat on the same beats would be the best next sound: I can fire an event for it if you want one.
- **Hotbar:** three slots. `Carrying` entries now also have `slot`. Swapping with full hands does not change the count, so `WorldSounds` stays silent on a swap.

## Dec 23, 2026, later: everything together (`mac/next`)

In it: the takeover that builds (CC4), the falls (CC11, first half), the opening (CC3 step 1), the two-player consoles (CC5), the launch (CC10), the endings (CC9) and the sound hooks (CC8). Nothing was heard, the Mac is muted.

### Checked in Studio

- **Opening, launch, all five endings:** every shot seen at full picture quality, in a narrow window. The launch both as a rider and as a watcher. They give the camera and the light back.
- **Falls:** POWER, WATER, AVIATION and SILOS seen. FOOD did not show the one time I looked, most likely because of how I skipped to it. Look again.
- **Two-player consoles (CC5):** both ends of all six screens looked at, at full size and at 0.62 of it, about what a phone gets. All readable, nothing cut off. The two-player test passes all 73 checks: all six work with two players and with one.
- **CC6:** Manifest, Patch and Flood keep the normal strike damage.
- **CC8:** done. Not heard yet, and the truck's engine is a new sound.

### Broken or worth changing, yours (two-player games)

Found by reading the code, not in play:

1. `Crisis.luau:279` `isAt` does not look at health, so a dead player still mans an end.
2. `OverrideDuo.luau:127` holding or repeating a wrong key costs again each time.
3. `BackupDuo.luau:126` a signature stays after that partner has left.
4. `Callouts.luau:73`, `client/Callouts.luau:58`, `Crisis.luau:361` the word list can change between the press and the lookup, so the wrong word is sent.
5. `DecryptDuo.luau:142, 172` a press that arrives after the step has moved on is charged.
6. `RadarTwo.luau:25` the name tags are small on a phone.
7. `RadarTwo.luau:26` the lock bracket covers the first letter of the tag.
8. `RadarTwo.luau:350` the text for a spotter who is alone.
9. `IsolateTwo.luau:419` TOP HALF shows through the message on top of it.
10. `ValvesTwo.luau:233` a line wraps in a narrow panel.
11. `Crisis.luau` `PARTNER_TEXT` still asks for a partner when you play alone.
12. Seen: in Ghost flights the tags of two planes that are close lie on top of each other.

### Changed in your files

- `tests_pure/support/roblox.luau`: 9 lines for CC4. New: `tests_pure/lights.spec.luau`, `tests_pure/endings.spec.luau`.
- `Story.luau` has two empty 3 second lines for the endings. Your sound cues follow the lines, so check they still land.

### Good to know

- **Low picture quality draws no lamps**, for about the first half minute and always on slow phones. Do not count on a light to make something readable.
- **Lights go through walls** unless they cast shadows. The floodlights outside the rocket lit its cabin.

### Not checked yet

Prying from the right side, a real phone, the drive out to the finish, FREEZE EON by hand, the errands, all sound, three rounds in a row and the new game after them.

## Dec 23, 2026, evening: the 12 two-player fixes (CC12)

Merged at `cd2ca94`, looked at in Studio at 0.62 size (about a phone) and played by the two-player test. **Not in version 8.** They go in the next update.

| # | Fault | Result |
|---|---|---|
| 1 | A dead player works a console | Fixed. New check in the two-player test |
| 2 | A wrong key costs again and again | Fixed. Four hits in a row cost once. New check. Whether 0.8 s feels fair needs a person |
| 3 | A signature stays behind | Fixed. New check |
| 4 | A callout arrives as another word | Fixed as far as seen: the right word arrives. The race itself was only tested outside Studio |
| 5 | A late press is charged | Only tested outside Studio |
| 6 | Small tags | Fixed. Readable on both sides |
| 7 | The bracket covers a letter | Fixed on the side I saw (tag on the right) |
| 8 | A spotter alone | Fixed |
| 9 | TOP HALF shows through | Fixed, both halves |
| 10 | A line wraps in Pressure | Fixed. "SAY:" and "LET GO!" on two tidy lines, in amber |
| 11 | Asks for a partner when alone | Fixed. All six: both prompts say the same |
| 12 | Tags on top of each other | Fixed. Level 5, eight planes, 115 looks over 30 seconds: none touched |

- **Small, yours, no hurry:** at level 5 it is sometimes hard to see which plane a name belongs to, when the name sits at a corner of its plane and another plane is as close. A thin line from the name to its plane would settle it.
- **The two-player test:** its words for Ghost flights and Worm are updated, callouts are sent as words, and it waits for the row in Override before it types. Result: 78 passed, 0 failed.

## Dec 23, 2026, night: menu, crews, sidearms, calmer sound

After Samuel played version 8 on a phone. **Not published yet.**

### New

- **Main menu** (`client/Menu.luau`, `server/Lobby.luau`, `shared/Crews.luau`). You arrive on it: START, INVITE FRIENDS, JOIN A CREW (by code, or a friend's), CHARACTER (eight). A crew goes to a server of its own. After a game: PLAY AGAIN or MAIN MENU.
- **A break between rounds** (`Break.luau`, `BreakHud.luau`): how it went, the score, a clock, READY. Then the number of the next round, alone on the screen.
- **Drones** cut through a console with a red beam. If one gets through, the console blows and the base takes damage. Everybody has a sidearm while there is something to shoot (`Sidearm.luau`, both sides). Five hits. Swatting is gone, in the sorties too.
- **The first three assaults are slower.** With one or two players, a sortie is on top of one other thing at most.
- **Markers** were about 60 pixels off on a phone with a notch, and could lie on top of each other. Both fixed in `DutyHud.place`.

### Changed in your files (numbers only, Samuel asked for all of it)

| File | What |
|---|---|
| `EonVoice` | PITCH_BY_EAR 0 to 3, SPEED_BY_EAR 0 to -0.06, SUB_LEVEL .3 to .12, LOW_GAIN 5 to 1.5, HIGH_GAIN -7 to -3 |
| `Soundtrack` STING_LEVEL | Small .035, Hazard .06, Big .1, Fear .08, Rise .1, Build .08, Taken .12 |
| `Soundtrack` STING_REST | Small 14, Hazard 9, Big 6, Fear 10 |
| `Soundtrack` LEVEL | Rise1 .085, Rise2 .1, Rise3 .115, Rise4 .13, Climax .15, Doom .135 |
| `Foley` | DroneHit .3, DroneSmash .42 (cut 2.4, near 10) |

STING_REST and HIGH_GAIN were not on the list of numbers I may tune. Say so if they should go back.

### For you

- **Two pure tests fail because of the new pitch, and need 3 added to what they expect:** `scene_sounds.spec.luau:262` and `takeover_sound.spec.luau:148` (got -1, wanted -4). I left them alone, they are yours.
- Your line from callsign to plane (`06daa42`) is merged and looked at: see CC13 below.

### Checked in Studio

- The two-player test: 78 passed, 0 failed. To run only some parts, set the Workspace attribute `TwoPlayerOnly`, such as `opening,keys`. "Both keys stop it" can fail when the Mac is busy: run it again.
- `tests_pure/lobby.spec.luau`: the trips between servers with pretend teleports that fail in every way. 9 passed.
- New crew test, two players (21 passed): `ExecuteMultiplayerTestAsync(2, "Crews")` with the Workspace attribute `Menu` set to true.
- Phone size, by eye: menu, characters, join panel, a drone shot down with the FIRE button, break card, end screen.

### Not checked

- **The trip to a crew's own server.** Roblox does not allow it in Studio. Only the published game can show it.
- A code from a private server that somebody owns: it most likely does not work from outside. And two crews can in theory draw the same code (about 105,000 codes).
- The new sound and voice, by ear. The Mac is muted.
- Shooting the drones that chase the car. INVITE FRIENDS. A real phone.

## Dec 23, 2026, night: CC13, the thin lines

Level 5, eight planes, phone size (iPhone 17 Pro), the spotter's console, one player.

- **Works.** The lines are easy to see and every name clearly belongs to one plane, also with two planes close together. Leave `Tags.THREAD` at 2.
- Not looked at: the gunner's console, and a line with the lock bracket on.
- **The one-player radar does need it.** At level 5 a plane sat on top of another one's name (PDT2.. under FDX941). It should use `RadarTags` too.

The menu, crews, breaks and sidearm code is on `setup/rojo-starter` (`60341b9`), so the drone and shooting work can build on it.

## Dec 23, 2026, night: items, hands and faces (`cloud/items-faces`), merged

Played in Studio at phone size, but with keys: the test tool cannot tap more than once a run. Two-player test 78 of 78.

**Works**

- Put away, take out and DROP with a repair kit. The four thumb buttons (PUT AWAY, DROP, LIGHT, RUN) are clear of each other and of the jump button.
- Extinguisher: it goes away with Z, comes out with 4, and X puts it back on the wall. It can be taken again after. After dying with it out, the hand is empty again on respawn.
- Fuel cell: picked up, put down with Z, lies on the floor near the player.
- Faces: all eight looks read as stern, in the hall's light. Nothing floats off the skin seen from the front.

**Not looked at:** the PUT AWAY button by real touch, SPRAY with the button, the extinguisher on the back, several things on the belt, prying with the crowbar on the belt, the crate, the cable, the rocket part, getting in the car with something out, the pad, and faces with a turning head.

**Tests:** `support/roblox.luau` now has its own `FireClient`, which hid the recorder in `lobby.spec`. The spec is fixed. Still 2 red, both yours: the voice pitch in `scene_sounds.spec` and `takeover_sound.spec`.

`Models/Staff` (the eight new people) is not in yet: uploading waits for Samuel's OK in this session.

## Dec 23, 2026, late: `cloud/drones-fires` merged (days, drones, shooting, fires)

One player at phone size (iPhone 17 Pro), then the two test runs: TwoPlayers 78 of 78, Crews 21 of 21, 412 pure tests.

**Drones and shooting**

- Bomber: easy to see over the yard from the garage door, with its red line, bracket and "HEADS FOR THE GARAGE". Went down in one short burst with the FIRE button held. The arm points at the target and PUT AWAY shows for the gun.
- Let through at THE POWER LINE: the dive is quick, the lights dip and a POWER SURGE fire follows.
- Spy: EON SEES YOU shows. It sat right under the top box on a phone, so I moved it down (`DroneFx.luau`).
- Nothing flew indoors.

**Fires:** POWER SURGE as above, and one at the fuel cell after its blast. That one only said FIRE, now BLAST FIRE (`FireCauses.LOOKS`). A lost Override was not seen through to its fire.

**Days (CC14)**

1. Won day in the short test build: night film, medals, card with READY. "DAY 1 · HELD 0/4" and "DAY 3 · HELD 1/4" fit on a phone. A lost day by hand was not watched; the two-player test plays one.
2. 23 of the 27 pictures looked at one by one, no errors, no camera in a wall, and camera and sky come back afterwards. Not looked at: DeadPOWER, DeadWATER, DeadAVIATION, DeadSILOS. To improve:
   - **Dawn5:** the smoke is stacked balls. Use particles.
   - **News1:** the faces on the screens are flat cartoon circles, close to the childish look Samuel just turned down.
   - **News4:** nearly black after two seconds.
   - **Held1:** the red box beside the cup reads as nothing.
   - **By day,** the city blocks are flat navy boxes with lit windows. They need a daylight colour (Dawn2, Dawn4, Calm3, and in play).
3. Skipping: not tried.
4. Sky: first light and full morning look good through the yard. Dusk and the frame rate not checked.

**Still to check:** how shooting feels by hand on a real phone, aiming by dragging, reload, shooting from the car, THE SWARM and FIRESTORM, sounds by ear.

## Dec 23, 2026, 7:16 PM ET: version 9 is live (private)

- Published from `mac/v9` at `8345cc4`: `3ae5d8b` + `cloud/two-player-wip` (`607520b`) + the eight new people. As Samuel was told: menu, crews, days, items, and still the indoor drones. Before publishing: 346 pure tests, TwoPlayers 78 of 78, Crews 21 of 21, and the script hash in the place was the same as the build.
- **The eight new people are in** (`Models/Staff`, 85 meshes, model asset 129512222312470). `crew2.glb` and `parts.json` now come from the finished 1 PM build of the same people; the one on GitHub was an older run of the script. Your change (nobody wears the stubble) is kept. All eight face the right way and look stern, seen in a row in the hall and one in the menu.
- Not checked: the new people in a day film, and crews moving between live servers.
- `setup/rojo-starter` is ahead of version 9: it also has the outside drones, shooting and fires, for version 10. No OK for that yet.

## Dec 23, 2026, 7:40 PM ET: version 10, and what Samuel said about version 9

- **"Too much info on the screen with the header up top. Maybe some of this just needs to be in the control room."** The box is one short row now: clock, base, day, and a red `EON HAS 2/3` only while it holds something. The systems, NEXT, rounds held and the takeover steps are on the map wall (`PhaseHud.luau`, `Screens.luau`).
- **"Water needs to be clockwise to tighten."** The wheels in the water room and on the errands turned anticlockwise. Now clockwise, measured in Studio. In the mini games, dragging backwards no longer tightens.
- Tests: 412 pure, Crews 21 of 21, TwoPlayers 78 of 78. An earlier run of the same version, before these two changes, failed "both keys stop it" once; it passed on the next run, cause not found.
- **Version 10 is live (private)** from `a1bab22`: outside drones, shooting, fires, days, the new crew and the two changes above.

### For the cloud side: four things from Samuel, please take these

He said "Feel free to delegate anything to duet". The Mac side has started none of them, and will merge and play them in Studio.

1. **Alarms show twice.** "The actions like launch silos seems to show up on the screen twice." The same alarm is in the list on the left and on its marker, both with the countdown (`CrisisHud.luau`). Seen here too: OVERLOAD POWER twice on a phone.
2. **Only the nearest task, and only close to it.** "Currently it shows me all the tasks to click. I think it should only show me the nearest one and when I'm close to it." So one marker or button at a time, near the player. My thought, not his: a far alarm still needs some way to be noticed, such as the one list, the wall, or sound.
3. **"The car doors don't work."** He was on a phone, probably in version 9. Not looked into yet. The new door models are not uploaded, so this is about the doors that are in the game now.
4. **A pole in the car scene.** "There is a poll in one of the roadsters scenes." "With all the cars." Read as a pole standing in the way in the scene with all the cars. Which scene was not checked.

**Dec 23, 10:25 PM ET, from the cloud side:** 1, 2 and 4 are done on `cloud/fixes-v9`, 3 on `cloud/hunt-day`. The pole was the dead street lamp by the bridge, inside a car of Dawn4. What to look at is at the top of `HANDOFF.md`.

## Dec 23, 2026, night: the hunting day, first run in Studio (branch `hunt-publish`)

**Not published and not merged into `setup/rojo-starter`.** Samuel went away and asked to hold everything that needs an OK. The live version is still 10.

Played alone at PC size, on a muted Mac. Samuel said PC first, mobile later. Most of the travelling was done by moving the player and the car with test commands, the trace was filled with `HuntTrace` and the base kept up with `HuntBase`. So this says that the parts work, not how a whole day feels or how hard it is.

### Works

- HUNT EON next to START. The button started the day (checked on an earlier build tonight).
- START: menu, opening scene, first alarm at POWER. Nothing of the hunting day shows there.
- One real alarm (PRESSURE) opened with E and beaten with the keys. It gave a dot on the trace.
- Calls: a false one cut with C gives two dots, a true one trusted helps too.
- FOUND IT, the drive over the jump with boost (PLANT and STATION), guards shot with the mouse, plugs pulled with E, the core to the car, home. All three hideouts were used. Two plugs in one trip works.
- Losing: down with nothing pulled, the car comes back and it goes on. Going home without the core loses it. Base at zero gives the losing card.
- The win card, and AGAIN: a new day with a new word and names.
- No script errors from the game. Images and sounds without permission still fill the console in Studio.

### Fixed or changed

- **Screen (Samuel: too much clutter, not realistic):** the trace and the plugs are on the wall board. On top there is only a small clock and the base, and a far alarm takes that place. The trace strip shows for 4 seconds when something changes.
- **Keys:** a number takes its item out, the same number puts it away. Backspace drops.
- **Flashlight** is an item in slot 1 for everybody, in both games. F still works. It is lit while it is held.
- **The core next to the last plug:** E took the core instead of pulling VOICE, and that ended the strike. It is now only offered beside it.
- **Item name and tip** sat under "WALK TO ...". They are left of the bar now.
- **"..."** was sent to the voice service and refused. A line without letters is not sent any more.
- **More fun:** a win ends with a sunrise, and going past home at full speed with the core counts. See `docs/HUNT_DAY.md`.

### Not checked

- Script analysis: there is no way to run it from here. Please look at the Script Analysis window once.
- A whole day at normal speed without shortcuts, and if it is fun.
- Any sound.
- Two or more players.
- Touch: looked at once in a phone view before the last changes, not played.
- Running out of daylight.
- The published copy, because nothing was published.

### Worth changing

- With a full trace the guards are hard alone: standing in the open at the plugs put me down in about ten seconds.
- The end card shows the car's key help dimly behind it if you were driving.
- In the normal game one alarm shows three times: top middle, top right and on its marker.

## Dec 23, 2026, about 11 PM ET: the hunting day with the 50 models (`cloud/hunt-models` merged into `hunt-publish`)

Samuel: "The 50 models can be added". **Published as version 12** on Dec 24, 2026, 8:18 AM ET, from commit `85b71a6`, after Samuel said yes. Same private place, still private. The bigger base is off. 681 tests pass. The only clash was `ItemKinds.luau`: four slots, and the model names.

### Seen in Studio, alone, PC size, muted

- The hunting day and START both begin without errors. START: menu with both buttons, opening, first alarm at POWER.
- Street lamps, saw horses and the crowbar on the ground and in the hand. The west jump is clear.
- The pistol in the hand, flash at the muzzle. The bomber: shot down in about three seconds, it falls and smokes.
- Crowbar with real keys: E picks it up, 2 puts it away and takes it out, Backspace drops it. Its name and tip sit left of the bar.
- One strike at the PLANT on the last build: four guards, all three plugs, the core in the car, past home at a speed of about 100. It counted. Clock gone, sunrise, win card.

### Fixed

- **The crowbar under the west truck** (also in version 10): from close by the prompt showed, but nothing happened, because the truck was in the way of the server's check. And E often got you a seat in the truck. It now lies half out, between the door and the tailgate. The other hiding places on the ground were measured and are fine. The ones on the roof were not.

### Not checked

- Spy drone, search lamp, power plug and gale fan together with the hunting day code. They only come later in an assault. They were seen on `cloud/models`.
- Screwdriver, key card, repair kit and trap drive in the hand. Card readers, fuse boxes and lamps up close.
- Frame rate, phone, sound, two players, script analysis.

### Worth changing

- "It is morning" shows about two seconds before the sky is light.
- A guard can hover almost straight overhead, which is hard to aim at.

### The published copy (version 12)

Opened fresh from Roblox in Studio: its scripts match the commit in count and size, the menu shows START and HUNT EON, and HUNT EON starts the day without errors. Not joined through the Roblox app.

## Dec 24, 2026: version 13, the new guns, driving, wide map and phone fixes (`cloud/next` b98c2ce, with one START in d5fe65c)

**Published as version 13** at 11:57 AM ET, from commit `d5fe65c`. Same private place, still private. The bigger base is off, nothing new was uploaded. 836 tests pass. Samuel chose to publish before the play list was done.

### Seen in Studio, alone, PC size, muted

- Starts with no script errors, on the menu and in the hunting day. `WideMap` is on, about 6,500 parts at the menu.
- 60 frames a second in the hall and at the gate outside.
- The sidearm comes out with 2, into both hands, and the mouse turns the view. A few shots and an aim gave no errors. Nobody looked at how they feel.
- E gets into the car, it drives out of the garage and the gate, the stage goes to "Strike", and the sign for the jump shows.
- One wide START. It starts the hunting day.

### Not checked

The shotgun, the jump and the town, the fight, the way home, the tunnel, two players, a phone, and everything by ear.

### Worth a look

- A red edge fills much of the screen outside while an alarm runs at the base.
- The driving help lies over the item bar and G GET OUT lies over its last line.

### The published copy (version 13)

Opened from Roblox in Studio right after publishing: all 220 scripts match the commit, `WideMap` is the only attribute on Workspace, and a real click on START starts the day. One error, in Studio only: it may not read the saved ranks there. 34 frames a second this time, just after the start, against 60 before: measure again. Not joined through the Roblox app.

## Dec 24, 2026, afternoon: the bigger base with version 13 (`mac/bigger-base`)

**Not published.** `BiggerBase` and `WideMap` are both on here. 844 tests pass. Alone, PC size, muted.

### Seen in Studio

- START starts the hunting day, 60 frames a second, no script errors. Nothing of the new map stands inside the base's rooms, and a walker finds the way through the stairs, the back stairs and each basement doorway.
- A strike: into the car, out of the gate, and home again with nothing pulled. The day goes back to holding the base. The car was put near the gate by script for the way home.
- The harder Radar (level 3) opens and runs at its own desk in the control room.
- The camera on the main stairs is fine. All signs face the reader.

### Fixed

- **The red edge** grew with the trace, so the closer to a strike, the less you saw. Off on a hunting day. A fire's heat still does it. **Version 13 still has it.** So do the glitch lines across the view.
- The lamp in the stairwell hung in the air. It is under the top landing now.
- The door signs sat behind the lugs of the door frames. They hang higher now.

### Not checked

Bringing a core home with the bigger base, the ladder and the pole on this build, two players, a phone, sound, a whole day.

### For Samuel to say

- The hall's lights go red as the trace fills, by the same old rule as the edge. Left as it is.

## Dec 25, 2026: version 16 (`mac/machines` 26e7cb4)

**Published as version 16** at 6:01 AM ET, on Samuel's word. Same private place, still private. All scripts compared byte for byte with the commit, smoke test in the real place clean.

Tests: the whole suite on 53b7e79 had 1130 passed. With assets/air merged 1121 passed and 17 failed, all in hunt_server's stand-in for Props; fixed, and those specs pass (145). The whole suite has not been run again on 26e7cb4.

Not in it: EON's things and the walker's surface, the vehicles, the bridges and the town (`mac/machines-eon`, `-vehicles`, `-country`).

Not seen in Studio: the roof gun firing, the shotgun in the hand, the field shot of THE LAST WAR with the new missiles, a car sinking, the turret coming off.

## Dec 25, 2026: while Samuel played version 16 (`mac/machines`, not published)

- "I think we need more bots and stronger bots": a raid has 3 walkers alone (was 2) and up to 8, one more from day two on. From day two, or with a crew, the last ones are HEAVY: taller, nearly black, plates that turn half of a body shot, two shots in a row, a harder blow. They stay in the yard. All get tougher by the day. Two at the rocket for one player, and more at the hideouts (`RaidRules.luau`, `PadRules.luau`).
- "Is there a way to tell the time for the code book?": there is, on the call, but he did not see it. It is larger now, and a clock stands beside the book. It has the time of day, and the line and time of a call while the phone rings.
- Seen in Studio: the walkers' baked surface in olive and white, a heavy one, the clock. Not seen: EON's core and boxes, the hideouts with more walkers, the rocket with two.

## Version 17, Dec 25, 06:57 ET (private)

Published from `mac/machines` 8944121, scripts matched byte for byte. Samuel on version 16: "Is the heli in the game?", "I think the bots can too", "anticlimactic for stopping the launches", "I have also never seen the server room", no run button on phones.

- Seen in Studio: the server room door, the fight at the core (first missile), the doors slamming over the silos. The win there was sent by hand, so nobody has played all three missiles in Studio yet; the pretend player in the tests has.
- Not seen: the helicopter on the first way home, the first day's raid by itself, running on a real phone.

## After version 17 (not published)

What only comes late is never seen, so: the worm is fought in the server room from the first day on (it was at FUSES), and one of the walkers on the first day is a heavy one.

Samuel, Dec 25: "That's too easy. Experienced players need more of a challenge." and "Hop and hover actions on the roadster don't really need to be different controls. Hover only is fine."

- EON forgot everybody between games. Now a win streak carries over: one game won starts the next a step up, three won two steps up, a lost game back to normal (`Nerve.known`).
- For a crew that is good, what gets through costs more (`Nerve.HARM`), clocks are shorter (never under two thirds), one more walker attack a day, and up in orbit less time and from step 2 no wrong satellite.
- Pretend players, alone, first game: new 16-40% as before, used to it 76-100% (was 86-100), good 80-90% (was 90-100). After one win: 46-86%. After three in a row: 16-66%.

Seen in Studio, Dec 25: one hover key (tap 11 up, held 14), the worm in the server room, the new car, town, bridge, truck and plant with their Blender surfaces, 60 fps on the Mac, a drive over the new bridge without a bump. Still wrong: pale lines between brick bays, a mirrored 07 on the truck's right door. Not seen: a phone.

## Version 18, Dec 25, 10:29 ET (private)

Published from `mac/machines` c2a3d07 with Samuel's yes. Scripts matched byte for byte. The pale lines and the mirrored 07 are gone, seen in Studio.

## Version 19, Dec 25 (live, private)

Seen in Studio on version 18: the launch fight played to the end with keys (three missiles, two arms, the panel shuts). Day 1 left alone: walkers after 25 s, the heavy one 7 s later, the worm at the core after about 4 minutes. The helicopter on the way home was not seen: no strike was driven.

New: walkers on the road. Driven at 120 into the one before the town: it stepped out, went down, the hull went from 100 to 98, and the next one stood at Rail road. New as well: on the third missile an arm that is down works loose after 7 to 9 seconds. That one is tested but not seen on the screen, and neither is a heavy walker on the road.

With a crew the launch now takes two: an arm at the core and one at the silo desk. Seen in Studio with one person at the core (both arms, both consoles calling). Two real people have not tried it.

A real strike, driven to the town: the walker on the road came, the helicopter came down over the houses and searched. It then circled for half a minute beside a car that had braked and stood in the open road, and never found it. In the rules it was never found, 20 times out of 20. Now it still shoots past, and after 5 seconds of silence turns back to where it last heard the car: found after 6 to 10 seconds.

New: the core's cut-off, a lever in the corner behind the core. Pulled in Studio on day 1: the alarm went, the lights went, EON answered, the prompt was gone. The core going dark was not seen from the front.

Fixed: the camera over the shoulder went through a wall close by on the right and showed the yard. Now it closes up. Seen in the same corner.

After the fix, the helicopter in a real drive: braked at 5 s, found at 11 s, a burst took the hull from 98 to 84. It broke off at the base and came back on the next way out.
- Blender models for the last flat doors on the map (assets/industry/yard.py, key RogueGates, asset 121723441539749): the wagon doors, the steel door of a hall, crates on the train, the planks of the crossing, boards over broken windows. Seen in Studio: both kinds of door open. Doors do nothing behind the main menu: Fixtures starts after START.

The hideouts from Blender (assets/hides, assets/hidegates): clock tower, lookout, signal box and semaphore, ferry house, jetty and boat, tunnel fan and stacks, dam control room, pump pipes; the rolling shutter and the barred windows on all of them. Seen in Studio: most of them closed; the town hall with EON in it (red windows, red light under the shutter) and with the shutter rolled up. The shutter was opened from Studio, not in a real catch.

A catch played in Studio (moved about with commands): EON got away from the town hall and the pumps, had nowhere left at the lookout, the shutter rolled up and the machine stood there. Found there: the wall switches (Fixtures.luau) took a closed shutter for a wall and hung in front of a plug when it opened, in version 18 too. Now they keep off shutters and out of the bays (none counted there).

The falling power pole, its strut, the road barrier and the message board come from Blender (assets/roadside). Seen standing, the barrier down, the pole laid down by hand; not seen: shot down in a chase.

The city in the films (assets/city, client/Scenes/City.luau): three kinds of tower, street lamps, pavement; the lit rooms sit in the windows, and so do the candles of the Blackout ending. Seen in Studio with a camera of its own, not in the running films. About 330,000 triangles while it stands there: watch the frame rate on a phone.

## Dec 25, evening: for version 21

- Samuel, on another device: "I don't hear a sound for the gun". Measured in Studio: the pistol
  peaked at 0.15, less than the click of its own slide (0.20), and 0.07 after the mix. The pistol,
  the shotgun, the silenced spare and what others hear of the pistol are about three times louder.
- EON turns one of our white guards. Seen in Studio: flicker, red, in by the garage, blows, the
  battery pulled from behind, back at its post and shooting at walkers again.

## Dec 25, evening: for version 22

- After the silent gun every recording was measured in Studio (114 of them, `shared/SoundLevels.luau`).
  About 50 were raised: feet on dirt, posts going by the car, shells going in, the phone, a guard
  taking aim and locking, the helicopter seeing you, the boost dying, valves of air, the walkers' feet.
- Some files begin with silence, so a car door came 0.7 seconds late and the garage smash up to 2.
  They now start where the sound does. Takes of one sound are about equally loud.
- Measured only. Nobody has listened to the new balance yet.
- The car was a sixth as loud as the music at 120 studs a second (0.009 against 0.056 on average).
  Motor, wind and tyres are about four times louder now (0.039), and the truck carries further.
- A white guard can be taken along ("With me", E). Seen in Studio: it walked in from the garage
  behind the player, stopped at the desks, and shot at walkers from the door with nobody at its
  box. Studio's screenshots leave out every BillboardGui, a plain test one too, so the prompt is
  not in the pictures; it was there and enabled. Not tried: a second player, EON turning it while
  it follows (tests only).

## For version 25

- EON's roadster, on the town road at 120 studs a second: rammed 5.5 seconds after it came (10 of
  the hull, alone), missed twice when the car braked, and rolled over. No script errors.
- Not tried: a real trip with it, a second player who shoots at it, a phone, its sound.

## For version 24

- Lights out: the walker held still in the light (0.02 studs in 2 seconds), crossed the dark
  hall in 6, and fell when the switch was thrown. Tried by one player. Two are not tried.
- Both main switches are in the hall's list as `DecorHub`: DecorKit puts "Decor" before names.

## For version 23: the dust storm (Dec 25, 2026)

- Seen in Studio at half past nine in the morning of a day: the wall over the town, the thick of it
  outside, the hall from inside. No script errors. 41 to 42 frames a second outside on this Mac,
  the same with all the dust off.
- Not seen: the helicopter turning back in it, driving in it, a phone, the wind (the Mac is muted).

## Dec 25, before version 24

- EON's roadster is out: Samuel tried it in 23 and it worked terribly.
- New: RELAY for two, a smoother hall (52 to 59 frames in the same spot), the siege walker, the bomber convoy, six ways for a day to begin, walkers with tempers.
- Two real clients in Studio: 16 of 16. They brought the siege walker down in 72 seconds of shooting. The panels took 11 and 20 seconds to open because this Mac runs both games; that was the earlier failure.
- Convoy in Studio: two shot down from the yard at 144 studs, the others turned back, the base stayed at 100%. Left alone they hit the garage.
- Not tried: a phone, the sounds (the Mac is muted), frame rate with the siege walker, a whole day played by a person.
- No tags in the air any more (Samuel: "I don't love tags on everything"): bombers, fires, walkers and consoles have no box. Out of sight, one small dot.
