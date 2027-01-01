# The sounds after Samuel's play test (Jan 1, 5:51 PM)

What he heard in version 92: only the Halberd sounds good, every other gun is "a tiny little click"; the metal hits and crits on robots are gone; "a really loud hum" anywhere on the map; the drone is too low.

Made on `cloud/jan1-all`, which is behind the Mac. Bring the changes over by hand, don't merge. Keep the Mac's own measured volumes wherever this page says nothing.

| What | Where | Change |
| --- | --- | --- |
| Sounds that never came | `client/Loads.luau` | The whole file. Copies of a file wait for the first one. One that was turned away is asked for again after 8, 8, 12, 20 and then every 30 s |
| A gun stuck on one voice | `client/LegendaryShots.luau` `start`, `client/GunSound.luau` `play` | One that is not ready is passed over. Before, `start` stayed on it for good |
| Who loads first | the same two | The six gun files, `Hit`, `Weak` and `Down` are urgent. Give the Mac's own hit sounds (armor, `HitDeep`, `DownLow`) the same |
| Guns as loud as the Halberd | `LegendaryShots.LEVEL`, `TAIL`, `LOUD`, `RING_INSIDE` | Vesper 1.3, Sidearm 1, Rifle 0.74, the rest as they were. `TAIL` is the ring after the shot. In a room a pistol had none left after 0.15 s |
| Paints with a shot of their own | `client/Rewards.luau` | LAST WORD, NIGHTJAR, THUNDERHEAD, AIR GAP, REENTRY and ZERO DAY: the gun's own shot, with the second sound of the paint over it |
| Hits | `GunSound.luau` | The same recordings, 1.4 times as loud: `Hit` 0.34, `Weak` 0.48, `Down` 0.36. The Mac's own hit sounds 1.4 times too |
| The hum | `client/Sounds.luau`, `client/Pack.luau`, `client/SoundSwap.luau`, `client/Dread.luau` | `Hum` and `Hum1` to `Hum4` are out. `Drone` is 0.1 to 0.2 (the Mac has 0.5 to 0.8), `BED_GAIN` 0.5, and `NestHum` gain 0.9 (the Mac has 2.4) |
| The drone | `SoundSwap.luau` `SMALL_DRONE` and `CarWhine`, `HazardHud.luau`, `SortieHud.luau` | `audio/real/drone/drone_small.wav`, one upload. Put its number in `SMALL_DRONE`. No `from` and `to` for it: the whole file goes round |
| The test | `tests_pure/loud_enough.spec.luau` | Fails if a gun has no recording, is 3 dB from the Halberd or has no ring; if a flat hum comes within 15 dB of the quietest gun; if a refused sound is not asked for again |

## What only Studio can show
1. A new session with nothing in the cache. 60 s after joining: which `AudioPlayer`s under `SoundService` are not `IsReady`? Do the same with version 92 first. That shows whether this was the cause.
2. An `AudioAnalyzer` on the master bus, `RmsLevel` and `PeakLevel`: each gun (peak within 3 dB of the Halberd), a hit, a crit, and standing still in the base, outside and far away (at least 15 dB under a shot).
3. If something still hums standing still: mute one bus after the other, then one player after the other, until it stops.
4. `AudioEmitter` in `Inverse`: is it silent past the far bound, or does it stay at that level? If it stays, every desk and engine is heard all over the map, and needs `InverseTapered` or its like.
