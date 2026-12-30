---
name: assault-work-in-progress
description: State of the rebuilt core loop (published as version 4 on 2026-12-23) and how to republish Rogue in the background
metadata:
  type: project
---

Published on 2026-12-23 (05:02 UTC) as place version 4 from commit 787fadb: assaults, four phases, POWER/WATER/SILOS with their own machinery and mini games, taken stations, crew suit, own sound pack. The two-player test passed all 36 checks.

**Not judged by ear:** all sounds were only measured, because the Mac stays muted.

**How to republish without taking the screen:** `git archive HEAD` into a clean folder, `rojo serve` it on 34872, open place 88772343993400 in Studio, enable the Rojo plugin window with execute_luau, click Connect at (420,184), then Accept at (438,251) in the same window (once it was a separate window with a GUID name), compare source sizes, app_menu File > Publish (needs request_access for RobloxStudio, it lapses), then check `/assets/v1/assets/88772343993400/versions`.

**Asset uploads** (audio, models) only work while the Rogue place is open, not the local test file: permissions belong to that experience.

Related: [[publishing-updates]], [[high-pressure-gameplay]]
