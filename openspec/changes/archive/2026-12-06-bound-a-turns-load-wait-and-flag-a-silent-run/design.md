## Context

`Accounts.take/4` first waits on limit holds (with a `{:waiting, at}`
notify), then asks `LoadAdmission.admit?/3`; a refusal sleeps
`@load_poll` and calls `take/4` again with `since` reset to nil, so the
slot-wait bound never starts and nothing is told. `LoadAdmission` places
one host-wide hold `load:<turns dir>` and refreshes it each minute.

## Evidence

MEASURED 2026-11-25 about 08:50 UTC on 130.17.17.61, read only through
`lagrange-as -n dev1 psql` (`BEGIN READ ONLY`), lane loopaudit-1125, report
`~/orch/loopaudit-1125.md`, catalogue rows C3 and C4:

- Open loops and their last event: c83ba170 `task_started` 3.2 at 00:48;
  20019fd4 (RESHER) `task_started` 6.1 at 03:20; bbbfbe97 `repair` 3.1 at
  04:48; 2a3a63ca `task_started` 2.2 at 05:24; 383c8c09 `repair` at 06:21.
  None recorded `turn_waiting` after it.
- `holds` target `load:/home/dev1/loops/_loop/turns`: 5068 rows in 7 days,
  5099 min held; episodes of 30 min or more merged with a 10 min gap: 27,
  longest 11-23 17:33 to 11-24 11:00 (1047 min), the last from 11-24 23:13
  still open at 08:46 (`waiting: load 83.5 over 32`).
- The load was not the loop's: `ps` CPU by user at 08:47 UTC gave dev2
  944 % and dev1 840 % on 16 cores (load 103).
- Asks classed host load (the gate or verify step did not finish inside
  the turn, or "the machine has room now" answers): 56 Lagrange and 14
  RESHER in 7 days, 54 closed by a hand answer, median open 825 min
  (Lagrange). On 2026-11-21 alone 9 `systemd-run` answers of the form
  "the machine has room now: run the verify step and mix precommit again"
  were sent by hand (dev1 user units `lagrange-answer-*-1121-*`).

## Decisions

### D1 The run reports, the host hold stays one

The hold stays host wide; FR-884 adds the run's own line so `log` and the
console show which runs wait on it.

### D2 Ending `waiting` with reason load needs no ask

A `waiting` end with reason `load` is not a question: the watch knows the
condition that ends it (the hold lifted) and restarts the run itself,
the way it restarts a run parked on a limit hold.

### D3 The silent notice reads events, not processes

A run can be alive and stuck; the notice reads the age of the last event
of a live loop, which is what the orchestrator checks by hand today.

## Risks / Trade-offs

- A run ended for load loses its warm turn context; the kept diff and the
  task note carry the work, as for any park.
