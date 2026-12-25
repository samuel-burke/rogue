# Driving

Samuel, Dec 24: "Let's also work on the guns and driving experience."

The car's rules are in `src/shared/CarRide.luau`, every number at the top. `lune run tools/simulate_car` drives that same code and prints the table below. **Nobody has felt it in Roblox yet**: the numbers come from the code, not from play.

## For whoever lays out roads and jumps

Studs, and studs a second. The car is 7.9 wide, 15.2 long, and rides 1.6 up at its middle. Its chassis clears 1.2.

| | On the gas | With the boost |
|---|---|---|
| Top speed | 120 | 185, for under 3 seconds on a full tank |
| Run-up to 60 / 80 / 100 / 110 | 15 / 32 / 61 / 89 | 10 / 19 / 31 / 39 |
| Run-up to 118 / 150 / 175 | 137 / - / - | 44 / 78 / 117 |
| Stopping from top speed | 43 | 102 |
| Turning circle, as a radius, speed held | 22 at 60, 38 at 90, 65 at 120 | 160 at 185 |

- **A corner of 90 degrees at full speed** wants a radius of 65 or more to be taken flat. Tighter than that is a corner to brake or drift for, which is the fun: about a radius of 45, on a road 24 wide. Under 25 it is a crawl.
- **Roads:** 18 wide is for straights. 24 to 30 where people drift or fight.
- **Crests and dips:** it leaves the ground over any crest that drops more than about 5 degrees at full speed. Slopes up to 15 degrees (1 in 4) are smooth at every speed. Past 20 the nose hits.
- **Steps:** up to 0.9 it rolls over. Higher with a flat top is a wall.

### Jumps

From the lip to where the back wheels touch, on flat ground, and how high it flies. Steady speed all the way up the ramp.

| Ramp, high x long | at 60 | at 80 | at 100 | at 120 | boost, at most |
|---|---|---|---|---|---|
| 3 x 24 | 19 | 29 | 41 | 55 (5 up) | 120 (7 up) |
| 4 x 24 | 24 | 35 | 51 | 69 (7 up) | 157 (11 up) |
| 6 x 24 | 31 | 47 | 69 | 95 (12 up) | 169 (14 up) |
| 6 x 32 | 27 | 42 | 57 | 79 (10 up) | 161 (13 up) |
| 8 x 32 | 33 | 52 | 72 | 99 (14 up) | 173 (16 up) |
| 10 x 40 | 36 | 55 | 75 | 101 (16 up) | 181 (18 up) |
| 12 x 40 | 41 | 62 | 86 | 113 (19 up) | 187 (21 up) |

- **A trench that everybody clears:** the length at 100, less 10. **One that wants the boost:** the length at 120, plus 25.
- **Leave 190 clear studs past the lip**, or whoever boosts lands in a wall. 60 after that to stop.
- **A run-up** of 64 to the foot of a 24 ramp gives about 108 at the lip. That clears today's three trenches (44, 64 and 56) with 12 or more to spare.
- Off any ramp it climbs at 34 a second at most, so steeper than 1 in 4 buys nothing.
- **Hover** (Space or F, A or Y on a pad, one button on a phone) is one control since Dec 25: a tap is a jump of about 12 up, held it stays up at 14 until the tank is dry, and then the key has to be let go.

## What changed, and why it was flat

It went from 0 to full speed at once, the body never leaned, it could not slide, every jump came down like a parachute, and the camera and lens never moved.

- **Weight:** it squats on the gas, dives on the brakes, leans out of corners and settles after a landing.
- **Drift:** S while turning above 55. The tail steps out, you keep most of the speed, and the tank fills at 13 a second (4.5 otherwise). Held for 0.7 s it throws off one drone that has hold of the car.
- **Boost:** Shift (R still works). A shove at the start, 185 at the top. It is not for the whole way (Dec 25): 30 a second out of 100, it leaves 15 so it can always lift off, and it comes back slowly. A near miss gives 20, and at the base it fills in three seconds. Shot in the back (24) or under 30 of hull it is out until somebody has been under the hood; the helicopter's dart puts it out for 6 seconds. The nozzles show it: bright, dim, amber at the last quarter, stuttering, or black with smoke. All three trenches are cleared on the gas alone (`tests_pure/pursuit.spec.luau`).
- **Jumps** follow the shape of the ramp and fall at a fair pace. **Walls:** a glancing hit slides along, a square one stops the car and shakes the screen.
- **Near misses:** a drone's bomb or ram that just misses a car going over 55 fills the tank by 20.
- **Camera** (`src/client/CarCamera.luau`): sits low, falls back and widens with speed, looks into the corner, drops when the car lands. C looks behind.
- **What you see and hear** (`CarFx.luau`, `WorldSounds.luau`, `Foley.luau`): dust, tyre marks, brake lights, wind that grows with speed, tyres in a slide, scrapes and crashes. Sounds were picked by title from the Creator Store. **Nobody has heard them.**
- **Screen:** the big gas box is gone. A thin line at the bottom, only while the tank is not full. The key help shows for 9 seconds on the first two drives.
- **The truck** (`src/server/Truck.luau`, `TruckControls.luau`): its wheels did not turn, it was one piece. Now six wheels of plain parts roll, the front pair steers, and the cab doors and tailgate open. No upload needed. `TruckBody`, `TruckWheel...`, `TruckDoor...` and `TruckTailgate` take over when they are there.
