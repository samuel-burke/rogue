---
name: waves-measured-two-clients
description: Dec 26 2026 — real two-client measurements show fires and deaths decide a wave, not tearing; the simulated win rates are not to be trusted yet
metadata:
  type: project
---

Two real clients (`ExecuteMultiplayerTestAsync(2, "Waves")`): good pair beats waves 1 to 4 in 17/26/76/77 s; an average pair beats 1 and 2, not 3 to 5. Machines go for people in the yard and tear almost nothing off the base. Fires from the bombers of wave 3, left alone, take the base from 100 to 0.

**Why:** the simulation (`PUSH=1`) lets breakers tear at the base, so the win rates told to Samuel for 45 and 46 were wrong, and so was the reason for the 46 cap.
**How to apply:** no win percentages to Samuel until the simulation has fires and machines that go for people. Measure in Studio before tuning. See [[version-46-live]], [[low-survival-rates]].
