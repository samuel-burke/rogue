# Handoff (Dec 30, 2026)

**Everything in the live game is on the branch `mac/machines`.** Version 62 is live and private; it was built from the tag `v62-live`. Later commits up to this one change notes only. All tests passed on that code (1388, and 35 for two players). The other branches named `mac/...`, `cloud/...` and `worktree-agent-...` are older steps or have been joined in. Two are other games, set aside: `outsmart` and `last-launch`.

Older handoffs: `docs/OLD_HANDOFFS.md`. What each version changed and what has been checked: `docs/PLAYTEST_NOTES.md`.

## Set up another computer

1. `git clone https://github.com/samuel-burke/rogue.git`, then `git checkout mac/machines`. The default branch is old: do not work from it.
2. Install Roblox Studio (signed in to the account that owns the game), Rojo 7.8.1 with its Studio plugin, Lune 0.11.2 and Python 3. Blender 3.3 only to change models.
3. `rojo build default.project.json -o build/rogue.rbxl` makes the game (create the folder `build` first). The models load from Roblox by the ids in the code.
4. `lune run tests_pure/run` runs all tests, about 10 minutes. A name after it runs one file. A wrong name says "0 passed".
5. Claude's notes on what Samuel wants: `docs/claude-notes`, start with its README. Save them to the new Claude's memory for this project. The playtester agent is `docs/playtester.md`: put it in `.claude/agents` and correct the path of the test file in it.
6. Only to change models: download `rogue-models.zip` from the release `models-2026-12-30` on GitHub. It has the originals, too big for git, in `models-main` and `models-machines`; if a file is in both, use the second. The game runs without it.

## The .rbxl files

They are all built from this code, and nothing has to be copied out of one.

- `newparts.rbxl`: the same game code as version 62, plus test scripts. `newparts2.rbxl`: version 61, plus the same.
- `v25.rbxl`: version 25, old. Everything after it was built on top of it. `v62.rbxl` is the live one.
- **The silo ending (THE LAST WAR) is in the live game, in full.** The `newparts` files set `FastTest` on Workspace, which cuts every film to 3 seconds: only the launch shows. To see it all in one, set `FastTest` to false, and `Hunt` and `HuntNight` to true, press Play, and once the last night has begun set `HuntSkip` = `Launched` on Workspace, on the server side.

## Rules that are easy to break

- Never save the real place from Studio. Code goes in through Rojo, then File > Publish.
- Two computers must not publish in turns without pulling first: the later one overwrites the earlier one.
- Before a publish: tests pass, and script counts in Studio match `tools/count_scripts.luau`. After it: check that the game is still private.
- No aim assist, no instructions on screen, no labels in the air, main things from Blender, few crews win. Making it public, store page changes and sound uploads are Samuel's decision.

## Open

1. Samuel to decide: the store description still says 1 to 8 players and mentions the jump. The game takes 12 and the jump is out.
2. The trailer (video 111946314648096) was still in review on Dec 27.
3. Never tried with real servers: rejoining a squad, Find a crew, a full crew of twelve, saving between sessions.
4. Not yet watched from start to end in Studio: the later shots of THE LAST WAR and of the rocket film. They pass their tests.
5. Phone and gamepad have not been played since the aim assist went.
