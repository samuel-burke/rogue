---
name: light-models-for-simple-tasks
description: User wants simple work such as playtesting handed to agents on a light model to save tokens
metadata:
  type: feedback
---

Hand simple, well-defined tasks (playing or testing the game in Studio, routine checks) to agents on a light model such as Haiku. Keep design and code in the main session.

**Why:** The user asked for token-saving strategies while working on Rogue in long runs.
**How to apply:** Use the project's `playtester` agent (`.claude/agents/playtester.md`) with a short brief, and ask for a short report. This is standing permission to spawn agents for that kind of work.
