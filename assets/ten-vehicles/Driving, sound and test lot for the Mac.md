# Ten new vehicles: driving, sound and the test lot

For whoever puts them into the game in Studio. Read `How to bring them into the game.md` first: it says how the pieces are placed.

**What the owner asked for:** add the finished vehicles to the game, each with its own feel, realistic engine sounds with gears, and whatever else makes it a really good driving game. Also a small parking lot by the base with every vehicle in the game, for testing.

**What this was written against:** the branch `mac/machines` at commit `a15d7ca` (Dec 30, version 62 live). Your driving code is newer. Where the two differ, yours wins: take the ideas and the numbers, not the lines.

**What has not been tested:** none of the Luau here has been run, and nobody has heard the sounds. The gear logic was run as plain arithmetic: every vehicle goes up and down through its gears without jumping back and forth. All speeds, grip, gears and volumes are starting points to tune by driving.

## What can start before the models are there
None of this needs a new model.
1. **The test lot**, with the vehicles already in the game and ten empty slots.
2. **Gears and engine sound:** `Gearbox`, `EngineVoice`, the two new handling fields and the optional pull input in `CarRide.step`. Try them on the Scout or the army truck. The roadster drives and sounds exactly as it does now.
3. **Driving feel:** the list under "What makes it a good driving game".

Turret control waits for the first new vehicle that has a gun: at `a15d7ca` the only turrets are on the base's roof.

## How the files get here
They come on the branch `cloud/ten-vehicles` in this repo, in `assets/ten-vehicles/`. It starts from `mac/machines` and only adds files, so it can be merged or just read. The guides and the Luau come first, then `<name>/<Name>.glb`, `<Name>_parts.json` and the two crash versions of each vehicle as it is finished. A later push may replace a GLB with a better painted one. Shapes, names and parts.json stay the same.

## Order of work once the models are there
1. One vehicle all the way first: the **Packer** (electric, no gears, two doors). Model in, drives, doors open, sound.
2. The **Ridgeback** next: it brings the gears, the engine sound and a gun.
3. Test lot, then the other eight one by one into their slots.
4. Crash versions, then guns on all three.
5. Tune with the owner driving. The owner decides how each one feels.

## The files
| File | What it is | Where it goes |
|---|---|---|
| `NewVehicles.luau` | seats, doors, chassis, wheels, handling and gears of all ten, measured from the models | `src/shared/` |
| `Gearbox.luau` | revs, gears, pull. Pure, so `lune` can test it | `src/shared/` |
| `EngineVoice.luau` | what to play, how loud and how fast, from the revs | `src/client/` |
| `VehicleSounds.luau` | the recordings for each | `src/client/` |
| `gearbox.spec.luau` | tests for the gears of all ten | `tests_pure/` |
| `TestLot.luau` | the car park | `src/server/` |
| `shapes.txt` | lines for `TruckRide.SHAPES` and `CAMERA_SIZE` | paste |

## What to upload to Roblox
Uploading waits for the go-ahead that comes with this hand-over. Run `tools/one_mesh.py` on each GLB first.
- 30 GLBs: ten clean, ten dented, ten smashed. Prop names come out as `PackerBody`, `PackerDoorL`, `PackerDentedBody` and so on, as `Props.has` wants them.
- Dented and smashed reuse the clean one's wheels, cabin, steering wheel and inside pictures. Upload those once.
- **These are heavier than the limits in `docs/BLENDER_MODELS.md`.** A clean one is 28,000 to 58,000 triangles, wheels counted each time, and the bodies run to about 14,000 (19,000 smashed). Roblox takes them. Keep them few in the world at once, leave RenderFidelity on Automatic, and try it on a phone before it goes live.
- **Pictures:** the outside color at 2048. The outside's other three at 1024. Everything for the inside at 1024. With all of it at 2048, ten vehicles would fill a phone's memory.
- Load the dented and smashed looks only when a vehicle first gets that damaged.
- Paint may look pale under the game's lights, as at the silos. Set the lights before you change the paint.

## Hooking up the driving
They are driven like the town's vehicles: `Truck.add(spec, parent)` on the server, `CarRide.step` with a handling table on the driver's side.
- **Specs:** let `TownCars` build a spec for any name in `NewVehicles`, e.g. `TownCars.addKind(name, parent, at)`. Two new things: `walls` is a list of boxes where `cabin` was one, and the Longhaul's back doors name the second model in `alsoProp`.
- **Handling:** `CarRide.HANDLING[name] = NewVehicles[name].handling`. Two fields are new. `steerIn` stands in for `STEER_IN`. `soft` says how much it loses off the road: `on(SOFT_GRIP)` becomes `1 - (1 - on(SOFT_GRIP)) * soft`, the same for the others. Without the field, both stay as today, so the roadster must drive exactly as before. Keep that as a test.
- **Gears:** in the driver's frame, `Gearbox.step(...)`, then multiply the launch in `CarRide.step` by `Gearbox.pull(box)`. Pass it in as an optional input, 1 when absent. Bend the shape of the pull, not the top speed.
- **Server:** add the lines in `shapes.txt` to `TruckRide.SHAPES`, or an empty one brakes like the army truck. If the server checks speeds anywhere, `most` is the fastest each should ever go.
- **Doors:** `TruckControls`' list `DOORS` needs these as well: `Ramp`, `Hatch`, `GateTop`, `SpareArm`. Hinge, axis and angle come from `parts.json`. Never assume an axis is straight up. Outrider: spare arm out, back window up, then the tailgate down. Shut in the opposite order.
- **Other tables to fill:** `CAMERA_SIZE`, `HOODS` in `VehicleHurt.luau` (use `hood`), and anything else keyed by Kind. Search for `Interceptor` to find them all.

## A feel for each one
Seconds are from the arithmetic, on a flat road.

| Vehicle | Drive | To 60 | Top | What it should feel like |
|---|---|---|---|---|
| Packer | electric, one gear | 0.8 s | 92 | Light and eager. The empty back steps out when you lift in a bend. |
| Ridgeback | petrol, 5 gears | 2.2 s | 90 | Bouncy and playful. Hardly notices leaving the road. Rolls a lot, forgives a lot. |
| Bulwark | diesel, 6 gears | 5.4 s | 64 | A wall on eight wheels. Slow to start, slow to turn, slow to stop, nothing pushes it aside. |
| Longhaul | diesel, 6 gears | 5.6 s | 68 | Long and swaying. You plan the corner before you get there. |
| Anvil | electric, 2 gears | 0.7 s | 108 | Heavy and flat. Pushes you into the seat, one clunk, pushes again. |
| Unit 07 | electric, one gear | 0.7 s | 102 | A machine, not a car. No lean, no slip, turns the instant you ask. |
| Goliath | diesel, 4 gears | tops out at 58 | 58 | The ground shakes. Rolls over what others go around. |
| Outrider | petrol, 5 gears | 1.7 s | 98 | Settled and easy. The one to take on a long trip. |
| Drover | diesel, 5 gears | 2.0 s | 96 | Strong and low-revving. Loose at the back when empty, calmer with people in it. |
| Bandit | petrol, 5 gears | 1.3 s | 106 | The wild one. Loud, tail-happy, made for dirt and jumps. |

One thing each that nothing else does, if you have time. In order of how much it adds:
- **Unit 07:** the back wheels steer against the front ones below 40, so it turns almost on the spot. Turn the wheel meshes too.
- **Bandit:** spins its back wheels off the line, with dust, and lands jumps softer (less spring, more travel).
- **Goliath:** a small camera shake for people standing near, in time with its speed.
- **Bulwark:** loses half as much speed as others when it hits something light.
- **Longhaul:** leans a moment late and swings back once after a hard turn.
- **Drover:** `grip` up 4 percent and `lean` down 5 percent for each person in it.
- **Anvil:** the harder pull comes back for half a second after its one gear change.
- **Ridgeback:** `soft` low as it is, plus a short bounce of the body on bumps.

## Engine sound with gears
A recording that only gets faster as you speed up sounds like a toy. What makes it real is that the revs **drop** at every shift, and that it gets louder and brighter **under load**, not with speed.
1. Three loops per engine: idle, pull, and a whine (a turbo, or the motor in an electric one). `Gearbox` gives the revs, `EngineVoice.mix` says how loud and how fast each plays.
2. Find the loop points by ear before anything else. Each recording needs 2 to 5 seconds that stay the same, and the revs it was made at. Set `from`, `to` and `at` in `VehicleSounds.luau`. If a recording has no steady part, pick another one: this decides how good it all sounds.
3. Put an `AudioEqualizer` between the players and the emitter, and set its `HighGain` from `mix.bright`: muffled off the gas, open on it.
4. During a shift the pull drops for a fifth to half a second. Play the shift sound then: a click in the road cars, a clunk in the Ridgeback, Drover and Bandit, air in the big diesels (part of 9112971598).
5. Foot off at high revs: one to three quiet pops from the Ridgeback and Bandit, a sigh from the turbo in the diesels.
6. Big trucks let out air when they stop, as the army truck does today.
7. Electric ones have no idle, no shifts (the Anvil has one) and no exhaust smoke. They sing higher with speed and hum down when slowing. They should not sound like the roadster: different recording, different pitch.
8. From inside, quieter with less treble. From outside, the whole sound.
9. Only the nearest three driven vehicles play all their layers. Others play one. Parked ones are silent.
10. Other players' revs: work them out on each client from how fast the vehicle moves and gains speed. Nothing extra to send.

Starting one: play the start sound on sitting down, hold the pull back until about 0.4 seconds before it ends, then fade the idle in. Never make the driver wait more than a second.

## What makes it a good driving game
Cheapest first. The first five do most of it.
1. **Camera:** falls back a little as it pulls away and comes closer under braking. The view widens slowly with speed, by about 12 degrees at the top. Eases, never snaps.
2. **Weight:** the nose lifts on the gas, dips on the brakes, and gives a small nod at each gear change.
3. **Tires you can hear:** a roll that grows with speed, different on tarmac, gravel and grass. A chirp before a slide, a squeal in it.
4. **Wind** from about 50 up, louder in the Bandit and Ridgeback because they are open.
5. **Landing:** a thump, a camera dip and dust, bigger for a bigger fall.
6. **Brake lights** that light when braking. Reversing lights if the model has them.
7. **Controller rumble:** low with the revs, a tap at each shift, a knock on a hit.
8. **Hits:** a hard one stops the engine sound for a blink, throws sparks and shakes the camera. A scrape only scrapes.
9. **Marks and dust** from sliding wheels, gone after some seconds.
10. **On touch,** steer a little towards the road's direction when the thumb is off. Never on a keyboard.

No text on screen for any of this. The owner asked for no on-screen instructions.

## Crash versions
Use what the roadster does: the sheet metal changes by the hull's health in `CarFx.luau`. Below **78** show dented, below **40** show smashed, back to clean when repaired.
- Swap body, doors, tailgates and gun. Keep wheels, cabin and steering wheel. Hinges sit in the same places, so an open door stays open.
- Hide the change behind the sparks and noise of the hit that caused it.
- Suggested feel: smashed loses about 8 percent of its top speed and the engine misses now and then. Never so much that it strands anybody.

## The guns on the Bulwark, Goliath and Ridgeback
The owner asked for this on every vehicle with a turret: it turns 360, tilts 180, and the front passenger works it. That includes any turret already in the game that isn't on a building.
- The **front passenger's** seat (the second seat in `NewVehicles`) aims and fires. Nobody stands at the gun.
- `RoofTurret.luau` on both sides and `TurretRules.luau` are the pattern: heat, aim checked on the server, the same limits.
- The movement, and how far it may tip at each bearing, is in `How to bring them into the game.md`. Clamp on both sides.
- Aim is about the vehicle, so the gun keeps its bearing as the car turns. Turning speeds to try: Ridgeback 200 degrees a second, Bulwark 130, Goliath 90.
- The passenger's camera goes up behind the gun while aiming and back when not. The driver's camera is never touched.
- Let go of the gun when they leave the seat, are downed, or the vehicle is wrecked.
- The gun's own passenger can't also fire a hand weapon at the same time.

## The test lot
Small, by the base, every vehicle in the game parked and ready to drive. `TestLot.luau` builds it.
- **Where:** east of the gate road, x 18 to 138 and z 88 to 160, between the lane and the launch loop. Picked from the numbers in `MapPlan.luau`. **Look at it in Studio first.** A horde comes in at (122, 73), just north of it, and trees may be scattered there.
- **What:** two rows of eight, facing a lane in the middle, way out to the gate road at z 124. The ten new ones, then Interceptor, Scout, Carrier, Warden, the army truck and the roadster.
- Park **second copies** of the army truck and the roadster if the code allows it. If there can only be one of either, leave that slot empty and tell the owner, rather than moving the one the game needs.
- **Easy to take out:** one switch, `Config.TestLot`, one file and one folder. Nothing else in the game may depend on it.
- `TownCars.all()` is read by the missions and the raid. Keep the lot's vehicles out of whatever counts or attacks those, or a raid will go for the car park.
- Handy for testing: each one goes back to its slot, repaired, when it has stood empty for a minute.
- Sixteen big models at once is only for testing. Turn it off for the live game unless the owner wants to keep it.

## Before it goes live
- The pure tests pass, the roadster drives exactly as before, and there are new tests for `Gearbox` (every vehicle reaches its last gear, none goes back and forth).
- Each vehicle: sit in every seat, open and shut every door, drive on road and grass, brake, reverse, jump, crash it to dented and smashed, repair it.
- Two players: the passenger aims while the driver drives, and both see the same gun.
- A phone: frame rate in the lot, then with the lot off.
- The owner drives them before anything is published.
