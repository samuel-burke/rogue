---
name: publishing-updates
description: How to publish the private Roblox game (ask first since Dec 23), and the Rojo Accept trick
metadata:
  type: feedback
---

On 2026-12-22 the user said yes to publishing future updates to the private Roblox game "Rogue" (place 88772343993400) without asking each time, and asked for frequent commits with GitHub kept up to date (branch setup/rojo-starter).

**Why:** friends are testing it and the user is often away.
**How to apply:** test first, then overwrite that same game. This covers updates only: ask before making it public, changing who can play, inviting people, or renaming it. Put the most important playable things first. See [[gameplay-is-team-mystery]].

**Changed 2026-12-23:** ask before every publish, see [[parallel-plan-with-cloud]]. Versions 7 and 8 went live that day, each with the user's OK.
**Steps that caught me out:** after Rojo's Connect the Accept button is in the main Rojo window or, sometimes, in a separate plugin gui named `edit_user_Rojo.rbxm_<guid>` (list_plugin_guis). The window looks blank until it is clicked. Then File > Publish through app_menu, and check the version number.

**Screen lock (Dec 24):** Rojo's main window does not appear and app_menu does not work while the Mac is locked. The first change list can be in a GUID-named Rojo window: press Accept at (448,296) there. After File > Publish a "Manage audience" window opens: press Done only.
