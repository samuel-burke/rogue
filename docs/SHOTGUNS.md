# Shotguns that sound like shotguns

Samuel, Jan 1: "The shotgun sounds need to be shotguns." Of three clips for each he picked "Original A, Breakwater C".

They were cut like the rifles: over in 50 ms, with a rifle's low end. Now only shotgun recordings are in the shot. Both files match the clips he heard to within -75 dB.

Two uploads, and they replace the two in `LegendaryShots.FILES`:

| File | Entry |
| --- | --- |
| `audio/gun_shotgun.wav` | `Shotgun` |
| `audio/legend_breakwater.wav` | `Breakwater` |

To bring over by hand with them, nothing else:
- `src/shared/LegendaryCuts.luau`: the blocks `Shotgun` and `Breakwater`. The old times don't fit the new files.
- `src/client/LegendaryShots.luau`: `LEVEL` Shotgun 0.64, Breakwater 0.55. `TAIL` 1 for both: the shot and its `Outside` are two halves of one recording. `LOUD` for both. `PUMP` (Shotgun 0.87) and the line in `play` that uses it.
- `tools/cut_guns.py`, `docs/SOUND_CREDITS.md`.

Measured from the files, as they play: Halberd -19.9 LUFS, Shotgun -17.9, Breakwater -17.2. Peaks are 0.96 in both files.
