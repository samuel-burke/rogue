# First Claude Code session: paste this in

Open Claude Code in your local `rogue` folder on the Mac and paste everything in the box below.

```
You are working on Rogue, my Roblox co-op game, in this repo. A cloud Claude also works on it in parallel on the branch cloud/cyber-systems. We split the work by area so we never edit the same files.

1. Read docs/PARALLEL_PLAN.md (who owns which files, branches, merge rhythm, shared contracts, your queue) and HANDOFF.md (what the cloud side built and how to playtest it). Follow the ownership map: do not edit cloud-owned files except the small shared edits the plan allows.
2. Show me git status and the current branch. If I have uncommitted work, list it and ask me before committing it.
3. Start task CC1 from the plan: commit my work in progress (after I say yes), fetch origin, merge origin/cloud/cyber-systems into setup/rojo-starter, fix conflicts as the plan says, run lune run tests_pure/run and both rojo builds, then walk me through the HANDOFF.md playtest list in Studio and write the results to docs/PLAYTEST_NOTES.md.
4. Push setup/rojo-starter only after the playtest, and never push to main or force-push.
5. Then tell me which of CC2 to CC6 can run next, and if two can run at once, set up a git worktree for each as section 5 of the plan shows so I can open a second Claude Code session in it.

Ask me before installing anything, publishing to Roblox, or making anything public.
```
