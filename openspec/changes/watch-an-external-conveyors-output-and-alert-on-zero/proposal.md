## Why

Draft from the RESHER lane `rsstand-1205` (2026-12-05). Not refined, no requirement ids taken yet: the refinement
takes them with `mix gatehouse.openspec.id_next coding-loop`.

A product may run its own work conveyor outside the loop: RESHER's 1C stand conveyor (`stand_auto.py`, a systemd
user unit `resher-stand`) authors, runs and reviews Vanessa scenarios on a Windows stand, and its output is "closed
scenarios". On 2026-12-05 it ran all day and produced nothing, and no part of the platform noticed:

- Every stand run reviewed from 10:49 to 13:13 MSK closed 0 scenarios (changes 83, 104, 103, 105, 111, 85, 89;
  matched 0, first pass 0.0). The closed count stood at 1375-1381 of 1616 from 03:50 to 12:50
  (`checkpoints.json`: 1375, 1377, 1376, 1375).
- The unit was `active` the whole time and restarted cleanly at 08:09; the health pass reads failed and
  crash-looping units (`coding-loop/FR-1962`), so a unit that runs and produces nothing raises nothing.
- The cause was found only by hand in the lane: 193 of the 216 scenario slots the stand ran that day were scenarios
  a verify lane had already closed, so even a passing run could not add a closed scenario.
- Three Claude sessions of the conveyor stopped on one account's usage limit (00:03, 03:45, 04:06) and each paused
  every new session for 30 minutes, while two other accounts had quota.

The lane built the watch inside the product (RESHER `screens/_tools/stand/health.py`): closed per hour and runs
closing 0 in a row; at 3 zero runs or a zero hour it switches the conveyor to a cheaper path and appends an
`INCIDENT stand: ...` line to a log the orchestrator reads each tick. On the 2026-12-05 data it would have raised
the incident at the third zero run (review 83, 11:24 MSK), almost 2 hours before the lane started. The decision itself is
generic: any external conveyor whose output per hour is counted needs the same alert, and the orchestrator should
not depend on each product's own log file.

## What Changes

- **An external conveyor declares its output.** A product's conveyor writes one JSON file per conveyor under the
  health collector's directory (`/run/lagrange-health/output-<ACCOUNT>-<NAME>.json`, or a path the product's
  `.gatehouse.exs` names): `{"name", "unit", "produced_total", "at", "batches": [{"at", "produced"}]}`. A batch is
  one unit of work (one stand run, one review); `produced` is what that batch closed.
- **Zero output is a health item.** The health pass reads those files and raises `output:ACCOUNT:NAME` when:
  - the last `zero_batches` batches (3 by default) each produced 0, or
  - `produced_total` did not grow over `zero_window` (60 min by default) while the unit was active.
  The item names the unit, the batch count, the window and the last nonzero batch. It clears when a batch produces
  again, and it repeats at most once per hour while it stays.
- **Stale output is a health item.** A file whose `at` is older than `stale_after` (30 min) while its unit is
  active raises `output-stale:ACCOUNT:NAME`: the conveyor stopped measuring itself.
- **The product keeps its own reaction.** The platform only alerts; switching the conveyor to a cheaper path stays
  in the product (RESHER: `health.py` `cheap` mode).

## Non-Goals

- No product logic in the platform: what counts as "produced" and what the conveyor does on zero output stay with
  the product.
- No change to usage-limit handling of the loop's own sessions; the account fallback RESHER built
  (`screens/_tools/stand/accounts.py`) is product code until a separate change offers it to every conveyor.

## Evidence

- RESHER stand log `screens/_tools/stand/auto.log` 2026-12-05: `review 83 finished: REVIEWED 83 4/10, notes: S01,
  ..., S10, differences: none` (11:24), and the same "every scenario noted" for 104 (11:38), 103 (11:53), 105
  (12:17), 111 (12:31), 85 (12:47, one difference), 89 (13:13).
- `python3 screens/_tools/stand/metrics.py` 2026-12-05: runs 83, 104, 103, 105, 111, 85, 89 each `closed 0,
  first_pass 0.0`; per day `closed` 12-03: 39, 12-04: 1, 12-05: -6.
- `verify_report.py` 2026-12-05: closed 1375 of 1616 (stand 352, confirmed 535, corrected 488), needs stand 241.
- Scenario slots run on 2026-12-05: 216; already closed 193; needing the stand 22 (lane computation over
  `auto.log` run lines and `_tools/verify/*.json`).
- Limit pauses: `review 106 stopped on the Claude limit; pause until 00:33`, `review 98 ... 04:15`,
  `explore 29 stopped on the Claude limit` (04:06).
- RESHER lane hand-back: `/home/dev1/lanes/rs1202/rsstand-1205.notes.md`.
