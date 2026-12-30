---
name: studio-separate-modules
description: Code run through Studio's execute_luau gets its own copies of game modules; use the test place's Bridge to reach the running game
metadata:
  type: reference
---

`require` inside `execute_luau` (Server, during Play) returns separate module copies, so calling functions or setting values there does nothing to the running game. Attributes and instances do work.
In the test place use `game.ServerStorage.Bridge:Invoke("Drops", "fell", ...)` or `Bridge:Invoke("shared/DropRules", "CHANCE", 1)` (tests_play/Bridge.server.luau on `mac/machines`). Found Dec 26 2026 after a false "it works" for version 27.
