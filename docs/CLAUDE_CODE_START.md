# First Claude Code session: paste this in

Open Claude Code in your local `rogue` folder on the Mac and paste everything in the box below. (Samuel already has this from the chat on Dec 23. It is kept here so it can be used again.)

```
You are working on Rogue, my Roblox co-op game, in this repo. A cloud Claude works on it at the same time and is still pushing to cloud/cyber-systems. We split the work by area so we never edit the same files.

1. Run git fetch origin. The plan is not on my local branch yet, so read it with:
   git show origin/cloud/cyber-systems:docs/PARALLEL_PLAN.md
   git show origin/cloud/cyber-systems:HANDOFF.md
   Follow the ownership map and leave the cloud side's files alone, except for the small shared edits the plan allows.
2. Show me git status and the current branch. If I have uncommitted work, list it and ask me before you commit it.
3. Do task CC1: after I say yes, commit my work, merge origin/cloud/cyber-systems into setup/rojo-starter, and fix conflicts the way the plan says. Run lune run tests_pure/run and both rojo builds.
4. Go through the playtest list at the top of HANDOFF.md with me in Roblox Studio. Nothing from the cloud side has been played or heard yet, so check sound levels too. Write what works and what broke in docs/PLAYTEST_NOTES.md, because the cloud side reads that file.
5. Push setup/rojo-starter only after the playtest. Never push to main and never force-push.
6. Do not merge cloud/two-player-wip into setup/rojo-starter. Its screens are unchecked. That is task CC5, in its own worktree.
7. Then start CC2 (main screen) and CC3 (the opening: its cutscene first, then the slower start), each in its own git worktree as section 5 of the plan shows. The other cutscenes (CC9 to CC11) come after, and their sound is already written. Fetch and merge the cloud side's work at least once a day.

Ask me before you install anything, publish to Roblox, or make anything public.
```
