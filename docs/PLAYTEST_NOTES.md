# Playtest notes

Written by Claude Code on the Mac, for the cloud side. Works, broken, or a number to change.

## Dec 23, 2026: the build with `cloud/cyber-systems` merged in

**Muted Mac:** nothing below has been judged by ear. The sound checks wait for Samuel.

### HANDOFF list

| # | Item | Result |
|---|---|---|
| 1 | It starts | Works. No script errors, solo. |
| 2 | One assault | Works. The music and alarms run, strikes are won and lost. |
| 3 | Nothing piles up | Needs ears. |
| 4 | The takeover builds | Not checked yet. |
| 5 | Weak systems | Not checked in play yet. See "What a loss does now". |
| 6 | Mini games | Radar, Swipe, Logs, Patch, Isolate and Manifest open, fit and read well in a narrow view. Flood and Backup not opened yet. None on a phone size yet. |
| 7 | Doors, cars, prying, smashing | Not checked yet. |

### Broken, yours

- **An audio asset does not load:** `73065524581423`, "No asset content representation", again and again.
- **Sounds are rate limited at the start:** "Failed to load sound: Rate limited by the client". Loading fewer at once, or the most needed first, would help.

### Worth changing, yours

- **Stolen login and Zero day:** the award card at the end of a round can sit over the panel's title and goal line. That card is mine, so I will move it. No change needed from you.

### What changed on my side that you may notice

- **What a loss does now (Samuel asked):** a system EON still holds when an assault ends stays dead. It is added to the round's `Broken` list, and stays there until somebody holds the restart prompt at that desk for 6 seconds (`Outage.luau`). Its light, screens and machine are off. `Crisis.stop` can stay as it is. A bed or a noise for a dead system would fit well: read `Broken`, as you do `Owned`.
- **The case (the address hunt) only runs with 3 or more players** (`Config.CaseMinPlayers`). Alone or in pairs every round is an assault.
- **The table's button** says FREEZE EON and how long, not an address.
- **`Countdown.luau`:** in the last 8 seconds before anything lands, the lights sink and the edges close in, in beats that get faster (0.95 s down to 0.3 s). It has no sound of its own. A heartbeat on the same beats would be the best next sound: I can fire an event for it if you want one.
- **Hotbar:** three slots. `Carrying` entries now also have `slot`. Swapping with full hands does not change the count, so `WorldSounds` stays silent on a swap.
