# Putting the real sounds in Rogue: guide for the Mac

Samuel, Jan 1, 2027: "No generated sounds in the game. All real sound effects." This takes the generated ones out. He said yes to putting these files on GitHub, and "We can use all the new real sound effects." Publishing needs its own yes.

## What the last commit does
The branch is cloud/real-sounds. It stands on cloud/skins-and-case-rules (e4a958c) with cloud/garage and cloud/ten-vehicles merged in, and all of this is its last commit. The Mac's code is newer (versions 82 to 87 and mac/v89-skins), so expect to do some parts by hand.
- No code uses our two generated effect files any more (134570844653697 and 80074686135425). src/client/PackRegions.luau is deleted.
- While a recording loads, that sound is silent. No generated stand-in.
- Library sounds made in a studio are replaced with recordings. docs/REAL_SOUNDS.md holds the rule, docs/REAL_SOUNDS_LIST.md every sound, docs/REAL_SOUNDS_CREDITS.md the licenses.
- Music (122098288275674) and EON's voice are not touched. Samuel decides about those.

## Steps
1. New branch from your newest code. Take only the last commit: `git fetch origin cloud/real-sounds`, then `git cherry-pick origin/cloud/real-sounds`. Don't merge the whole branch: the garage in it is the old six-bay one.
2. Search all of src for these numbers, also in code the cloud never saw, and replace any that are left:
   - 134570844653697, 80074686135425, PackRegions
   - 9117726024 (roadster whine): 9116930239
   - 9119413402 and 9119414082 (spaceship rocket): 9112812233 and 9112812185; for fire, 9112780462
   - 9114036693, 9114036717, 9114353539, 9114353374, 9125446564, 9118069484 (drones): see SoundSwap.luau and Dread.luau
   - 9125404340, 9125484526, 9125484367, 9125484743, 9125484709, 9119661511 (studio booms): 9113169432, 9113169429, 9113169252
   - 9125981410, 9125982245, 9126138210, 9126138070 (sonar, tones): 9119108239, 9119108923
   - 1837831782 (BRAAAMS): 9119077202, 9119077201
   - 9112777364: 9112838668
3. Measure every new recording in Studio as on Dec 25, and add it to src/shared/SoundLevels.luau. Four tests fail until then, on purpose. Don't make numbers up:
   9112775414, 9112780462, 9112812185, 9112812233, 9112838465, 9112838668, 9112838931, 9112838943, 9112839293, 9112839511, 9112839635, 9112839813, 9112889325, 9112972352, 9113169252, 9113169429, 9113169432, 9113417360, 9113524237, 9114265349, 9114523161, 9114523358, 9114523629, 9114523636, 9116930239, 9116930515, 9119077201, 9119077202, 9119077419, 9119108239, 9119108923. And 9114239378 and 9112971190, if missing.
4. Set volume and speed by what you measured. His rules: nothing too loud or too quiet, not cluttered, no pounding drums, no beeps that nag, no shaver sound for the drones, gears and a feel of its own for each vehicle.
5. Check these by ear or on the waveform, they are guesses:
   - WorldSounds Whine: steady part of the jet car, now 6 to 16 s
   - TruckControls CHUG_PART: steady idle of the Mack, now 40 to 80 s. WHINE: a steady part of the electric car
   - VehicleSounds: whine of Packer (1 to 6 s), Anvil (2 to 5 s), Unit 07 (6 to 16 s)
   - Loops: a click or a jump where they start again
   - CarWhine: the Huey at speed 2.1 must not buzz
   - Soundtrack WIN_STING: 9042047008 is a whole track. Freed uses its first 3 s
   - Alert: the ship's horn is cut at 2.2 s, at most once every 7 s
6. Play one round with everything in it, then ask Samuel to listen.

## Footsteps, only if he allows an upload
The library has nobody walking on concrete, so the code uses foot stomps. `audio/real/footsteps/step_1.wav` to `step_8.wav` are real shoes on concrete (BigSoundBank 1318, CC0). He told you to ask before you upload audio. On his yes, upload them and put the eight numbers in WorldSounds RECORDED.StepConcrete in place of the stomps.

## The original guns are not in here
Samuel picked the A sets for the original pistol, rifle and shotgun (Jan 1). They come with the legendary guns' files. Don't change GunSound.luau for this.

## Still unknown, left alone
Three silenced shots uploaded by players (138728682241099, 83499239189264, 128372311890958), four whooshes, and the robots' footsteps in the cutscenes. If he wants them out too, real recordings have to be found.

## Checked in the cloud
Every script compiles. The test folder ran in our own small stand-in for Lune, before and after the change. The only new failures are the four that want the new recordings measured (sound_levels twice, more_skins, rewards_screen). The same older tests fail in the stand-in both before and after. helicopter, hideouts, pad, road_walkers, watch and water were too slow for it, before and after, so they gave no result: run those first. `lune run tests_pure/run` is the real check.
Not run: Studio, a real server, Rojo, the type checker. Nobody has listened to any of it.
