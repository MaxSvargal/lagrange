## Why

On dev1 (2026-11-16) a RESHER prepush `beb2fd49` ended red after 113 s on a text check, and had waited about 40.5 minutes for a host seat before its first step, behind two Lagrange prepush runs of 100 minutes and more (design.md, Evidence). The seat did nothing for it: a red cheap step needs no seat. `let-a-short-proof-pass-a-long-one` tried to shorten that wait by predicting a run short from its product's history; its SCR-001 found that no dev1 run would be predicted short (`PREPUSH_QUEUE` is empty on dev1, and RESHER's other prepush runs took 542 to 4,816 s), and the owner accepted its option 2: run the cheap stage before the wait.

## What Changes

- **Cheap stage first, outside any seat.** A prepush that would otherwise wait for a host seat first runs the steps of the cheap stage (`testing/FR-1309`) that need nothing outside the stage, holding no host seat and no product seat (`testing/FR-1318`).
- **A cheap red ends the run with no seat wait.** The run reports the findings of the cheap steps, exits 1, and never asks for a seat (`testing/FR-1318`).
- **A green cheap stage waits, then skips.** The run then waits for its seat as today and, when it holds it, skips the steps it already passed on that tree through the pass ledger (`testing/FR-1319`).

## Non-Goals

- Predicting a run's length, short seats, and the role settings of `let-a-short-proof-pass-a-long-one`.
- Changing what the cheap stage is or what a cheap red stops inside a seat (`stop-a-prepush-at-its-first-cheap-red`).
- Taking a seat for the early cheap stage, or running expensive steps outside a seat.
- The order among runs waiting for a seat (`testing/FR-1239`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1318` and `testing/FR-1319` (added).

## Metric

- Host-seat wait of a prepush that ends in a cheap red: about 40.5 minutes for RESHER `beb2fd49` on 2026-11-16 (MEASURED, design.md Evidence); target 0 s, the run ends in about 30 s of cheap steps. ESTIMATE, not measured: of 255 dev1 prepush logs, about 22 ended red in a step under 60 s (`stop-a-prepush-at-its-first-cheap-red` Evidence), so about 1 run in 12 would skip its seat wait. Falsified by a prepush that failed a cheap step and whose `wait` events show a seat wait (`testing/FR-1318/S1`).
- Wall time of a green prepush: not longer than today by more than the cheap stage's own seconds, which the seat run then skips (`testing/FR-1319/S1`).

## Impact

- gatehouse: `Gatehouse.Gates.main/3` (the stage runs before `Gatehouse.HeavyRun.hold/3`), `Gatehouse.Gates.Cheap` (the steps that need only the stage), the pass ledger read by `run_with_ledger/3`.
- No role or product edit: the rule applies to every gate named `prepush`.
- Depends on `stop-a-prepush-at-its-first-cheap-red` (`testing/FR-1309`, the stage).
- Replaces `testing/FR-1314` and `testing/FR-1315` of `let-a-short-proof-pass-a-long-one` (its SCR-001).
