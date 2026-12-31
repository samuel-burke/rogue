# How to bring the vehicles into the game

Nothing here is uploaded to Roblox yet. Uploading, and adding the vehicles to the game, wait for the owner's yes. Driving, engine sounds with gears, the feel of each vehicle and the test parking lot are in `Driving, sound and test lot for the Mac.md`.

## What is in each folder
`Name.glb` is the model with its paint. `Name_parts.json` says where every piece goes. The paint is inside the GLB.
Each vehicle has a clean version, `NameDented` and `NameSmashed`.

## Placing the pieces
Same rules as `assets/patrol2/parts.json`: studs, Roblox axes, front is -Z, measured from the floor under the middle, everything sits shut.
- A piece goes at `vehicle * CFrame.new(center)`.
- A door, ramp or tailgate turns by `CFrame.new(pivot) * CFrame.fromAxisAngle(axis, math.rad(degrees * t)) * CFrame.new(-pivot)`, t from 0 (shut) to 1 (open).
- Wheels are one mesh, used at every place listed under `wheels`. `turn` is 180 on the right-hand side.

- Hinge axes are not always straight up. Some lean with the side of the car, so always use the axis in the file. Unit 07's doors open upwards.
- A side mirror that sits on a door is part of that door's mesh, so it swings with it.
- The full swing of every door, tailgate, hatch and ramp was tested: none cuts into the body.

- **Outrider:** the spare sits on `SpareArm`. Swing it out first, then lift `GateTop` (the back window) and drop `Gate`.
- **Bandit:** `Top` is the hard top. To take it off, hide `Top` and the glass of the four doors, so their windows read as rolled down. The cage underneath stays.

## The mounted guns (Bulwark, Goliath and Ridgeback)
What the owner wants on every vehicle with a turret: the gun turns 360, tilts 180, and the front passenger aims and fires it from their seat. All three have a front passenger seat. The models can do the movement. The controls are game code, still to be written at this step.
- `Turret` and `Guns` turn together about `gun.turret.pivot`. `Guns` also tips about `gun.guns.pivot`.
- With `B = CFrame.new(turretPivot) * CFrame.Angles(0, math.rad(bearing), 0) * CFrame.new(-turretPivot)` and `T = CFrame.new(gunsPivot) * CFrame.Angles(math.rad(tilt), 0, 0) * CFrame.new(-gunsPivot)`: the turret goes at `vehicle * B * CFrame.new(center)`, the guns at `vehicle * B * T * CFrame.new(center)`.
- Bearing 0 is ahead and 90 is left. Tilt 0 is level ahead, 90 straight up, 180 level behind.
- `gun.tilt` lists, for every 10 degrees of turn, the lowest tilt in front and the furthest tilt over the top before the guns touch the roof. Clamp to it, using the tighter of the two nearest bearings. From 0 to 180 nothing is in the way at any bearing.
- To write, the same for all three: seat the front passenger, give them the aim camera and fire button, let the server check aim and firing, and let go of the gun when they leave the seat or the car is wrecked.

## Crash versions
Dented and smashed have their own body and doors. They use the clean version's wheels, cabin, steering wheel (and the Longhaul's cargo deck). Hinges and wheel places are the same, so swap the body and door meshes and leave the rest alone. Doors still open.
When to swap: as the roadster does, dented below 78 of its hull and smashed below 40. Back to clean when repaired.

## Keeping the game fast
- Every mesh is under Roblox's 20,000 triangle limit. Turn on automatic level of detail (RenderFidelity Automatic) for bodies and cabins.
- Hide the Cabin mesh when nobody is near. It is about half of each vehicle and can't be seen from far away.
- Use simple boxes for collisions, as the current cars do, never the meshes themselves.
- Load the crash versions only when they are needed.

## Sounds
See `Sounds for each vehicle.md`.
