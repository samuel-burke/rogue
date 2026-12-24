# EON learns from the crew's trips

Samuel, Dec 24, 2026: "Is this just too easy and repeatable to win the day that way?" Then, to three changes of which this is the second: "Do all three."

Branch `cloud/eon-learns`, from `cloud/hunt-only` f9b32a0. **Never run in Studio. Nobody has seen or heard any of it in Roblox. No OK to publish.** Nothing was uploaded and nothing needs to be.

## What it does

| EON notices | After once | After twice in a row | The way round |
|---|---|---|---|
| **The road** (jump or bridge) | It watches that road: one more guard if they take it | The road is blocked. Drive up to the block and two more guards are waiting | The other road |
| **How many plugs were in reach when they left** | Two or three: one of them is sealed. One: two more guards | It runs as soon as the car leaves the yard. The trail stays at two dots | Another number |
| **The plug pulled first** (while all three are in) | It is locked until another one is out | the same | Pull another one first |

- **It learns only from what worked:** a core that came home. Not from a slow crew (over 115 seconds a plug), nor with less than half the base left. A lost core takes a step off everything, and a lost day clears it, unless they lost it by walking into what EON had ready.
- **It remembers from day to day,** not from game to game.
- **The last plug is always free.** With one left there is no other number and no other plug, so nothing is held against it. A blocked road still counts.
- **At most two more guards alone,** three for two or three people, four for four, everything together.

**What can be read before driving out,** as soon as EON is found:

- **The big wall:** a red cross on the blocked road and the red line on the other one, a ring on a road that is only watched, `GO WITH 3: ONE IS SEALED` under the dots it is about, `NOT FIRST` beside the locked plug.
- **Command:** "EON is at the DEPOT. The jump is blocked, use the bridge."
- **EON,** one line, the most serious: "You jump too often. I took the jump away." And as the trace gets to the number it expects: "Always two. Start the car and I am gone."
- Out there: two containers across the road with EON's eye on top, red lamps that beat faster once it has seen the car, and a steel clamp on the locked plug. The marker says `BLOCKED, GO ROUND`.

Nothing new is on a player's own screen.

## Play this, on PC, sound on

`/mnt/project-files/eon-learns/Rogue EON learns.rbxl` starts in a hunting day with a blocked jump, three plugs expected and HANDS locked.

On Workspace, any time during a day: `HuntHabits` = `JUMP JUMP 3 HANDS` is what EON has learned for the next place it is found at. A word twice is twice in a row, `""` forgets everything. `HuntTrace` = 4, 8 or 12 finds it.

1. `HuntHabits` = `JUMP JUMP`, `HuntTrace` = 4. The wall, command and EON say it. Drive west: is the block seen from the fork by Mill lane, in time to turn off? Does the car get past it anywhere? Does it look right from the front?
2. Drive up to it anyway. The lamps beat faster, a line says it saw you, and two more guards are at the machine.
3. `ROUND ROUND` does the same at both bridges. Look at the mill bridge and the dam road.
4. `3`, then 12 dots: go, and only two can be pulled. `3 3`: it is gone as you leave the yard, the car stays where it is, and it can be traced again.
5. `HANDS`: the clamp, no prompt on that plug, and it falls off when another plug is out.
6. Without `HuntHabits`, a whole game: is it ever unclear why something is different? Does it feel fair?

**Samuel's to judge:** is a blocked road after two trips too soon or too late? Is "it runs" fun or annoying?

## What the simulator says

`ROGUE_WIDE=1 lune run tools/simulate_hunt 1 learns` (or 2, 3, 4), 300 whole games each. *Same plan* jumps every time, waits for as many plugs every time, and listens to nobody. *Changes* looks at the wall. Whole games won, before EON learned and now:

| | alone: before | same plan now | changes now | 3 people: before | same plan now | changes now |
|---|---|---|---|---|---|---|
| New, goes for one | 35% | 25% | 27% | 50% | 37% | 44% |
| New, waits for two | 12% | 8% | 13% | 47% | 26% | 36% |
| New, waits for three | 1% | 0% | 1% | 7% | 7% | 7% |
| Used to it, one | 98% | 53% | 94% | 99% | 56% | 99% |
| Used to it, two | 95% | 53% | 95% | 100% | 49% | 100% |
| Used to it, three | 74% | 68% | 74% | 98% | 67% | 97% |
| Good, one | 100% | 10% | 100% | 100% | 22% | 100% |
| Good, two | 99% | 61% | 100% | 100% | 56% | 100% |
| Good, three | 99% | 62% | 99% | 100% | 40% | 100% |

- The players are guesses, so read it for the shape. What a guard more costs is a guess too: half of what a plug costs.
- **A good crew that reads the wall still wins nearly always.** This makes them change their plan, it does not make the trip harder. That is for the plug fights and the hideouts.
- New players who go out for one plug lose some games to it, most with three or four people.
- The other tables of the simulator play without anything learned.

## For the other two threads

| File | What changed |
|---|---|
| `src/shared/Habits.luau` | New. The rules, the numbers and every word. No Roblox in it |
| `src/shared/RoadBlocks.luau` | New. Where the ways go over the water and where each block stands |
| `src/server/EonReady.luau` | New. Builds the block and the clamp, and tells which way the car went |
| `src/shared/HuntDay.luau` | `Options.mind` and `hasRoads`, `day.prep`, `day.trip`, `day.posted`; `leave`, `pull`, `home` and `coreLost` ask Habits; new `road`, `note` and `locked`; effect `Eon`, and `Lost.isKept` |
| `src/shared/Campaign.luau` | `game.mind`, and `finish` takes `caught` as its last argument |
| `src/server/Hunt.luau` | Hands `shut`, `locked` and `onRoad` to `Sortie.hunt`. `HuntHabits` in Studio |
| `src/server/Sortie.luau` | A few lines each in `publish`, `clear`, `takePlug`, `stepHunt`, `stepRun`, `stepRamps`, `hunt` and `endHunt(isKept)` |
| `src/server/Nest.luau` | **One line** in `setPrompts`: the plug named in the model's attribute `Locked` has no prompt |
| `HuntWall`, `HuntHud`, `SortieHud`, `HuntMap` | What is read |

**A plug fight** can ask `HuntDay.locked(day)`, or the machine's attribute `Locked`. EON's favourite plug to defend is there already.

**A new kind of hideout:**

- **To let EON learn how they did it,** call `HuntDay.note(day, "sneak", "SEEN")` during the strike, with any name and value. Names in use: `road`, `count`, `first`, `isWarned`. It is learned when the core is home, and set back when one is lost, like the rest.
- **To ask what it knows,** `Habits.times(day.mind, "sneak", "SEEN")` gives 0, 1, 2 and so on. Decide at the moment it is found, put it into `day.prep`, and say it before they drive out: every answer needs a way round.
- **A hideout that moves, or with one road,** has nothing to block: give `Habits.prepare` `hasRoads = false` for it, and leave `shut` out of `Sortie.hunt`.
- **A longer trip looks like a slow crew.** `Habits.SLOW` (115 seconds a plug, from where it hid to home) is set for today's trips. If a hideout or a plug fight takes longer, raise it by as much, or EON stops learning. Then run the simulator again.
- **Guards sent by the hideout itself** are not in `day.posted`. The most in the air at once is still `NestRules.MOST`.

Checks: `tests_pure/habits.spec.luau`, and new ones in `hunt_sortie`, `hunt_server` and `hunt_wall`. Pictures: `ROGUE_BLOCK=1` with `tools/preview/country.luau`, `learned` with `tools/preview/board.luau`.
