# Driving

Samuel, Dec 24: "Let's also work on the guns and driving experience."

The car's rules are in `src/shared/CarRide.luau`, every number at the top. `lune run tools/simulate_car` drives that same code and prints the table below. **Nobody has felt it in Roblox yet**: the numbers come from the code, not from play.

## For whoever lays out roads and jumps

Studs, and studs a second. The car is 7.9 wide, 15.2 long, and rides 1.6 up at its middle. Its chassis clears 1.2.

| | On the gas | With the boost |
|---|---|---|
| Top speed | 120 | 185, for about 4 seconds on a full tank |
| Run-up to 60 / 80 / 100 / 110 | 15 / 32 / 61 / 89 | 10 / 19 / 31 / 39 |
| Run-up to 118 / 150 / 175 | 137 / - / - | 44 / 78 / 117 |
| Stopping from top speed | 43 | 102 |
| Turning circle, as a radius | 25 at 60, 45 at 90, 63 at 120 | 160 at 185 |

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
- **A hop** goes 16 up and lasts 1.15 seconds: 138 along at full speed. No trench under that can be made to need a ramp.
