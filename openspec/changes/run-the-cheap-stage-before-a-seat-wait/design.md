## Context

See proposal.md, Why. `Gatehouse.Gates.main/3` wraps the whole prepush in `Gatehouse.HeavyRun.hold/3`, so the run takes its product seat and a host seat before `run_steps/3` reads the cheap stage (`Gatehouse.Gates.Cheap.stage/3`, `testing/FR-1309`) and starts any step. `run_with_ledger/3` skips steps whose pass the worktree ledger or the content key store holds for a tree.

## Evidence

MEASURED 2026-11-17 on dev1 (`let-a-short-proof-pass-a-long-one` task 1.1): RESHER prepush `beb2fd49` took its product seat at once, then waited about 40.5 minutes for a host seat held by two Lagrange prepush runs, and its prepush step failed at 113 s on a text check. `text` is a cheap step (`stop-a-prepush-at-its-first-cheap-red` Evidence, 12 s to 57 s steps).

MEASURED 2026-11-17 on dev1 (SCR-001 of `let-a-short-proof-pass-a-long-one`): `PREPUSH_QUEUE` is empty there, so no prepush has a queue ticket and no history exists to predict from; RESHER's other prepush runs of 2026-11-16 took 542 to 4,816 s, median near 3,600 s. A prediction from them is long, so a prediction-based short seat would not have helped; a cheap stage run before the wait would have ended the 113 s run red in about 30 s with no wait.

## Goals / Non-Goals

**Goals:** a cheap red never waits for a seat; a green cheap stage is never run twice.

**Non-Goals:** predicting length; short seats; ordering waiting runs.

## Decisions

- **D1. The stage runs before `hold/3`.** `Gatehouse.Gates.main/3` runs the early cheap stage only when the run would wait for a seat (`Gatehouse.HeavyRun.waits?/0`, which looks and takes no seat), then enters `hold/3` only when it is green; a run whose seats are free takes them at once and runs its cheap stage inside the seat (SCR-001). *Alternative:* a short seat for the cheap stage. Rejected: it adds a seat kind and a setting for work that needs no machine bound.
- **D2. Only steps that need nothing outside the stage.** A cheap step whose `needs` or `after` names a step outside the stage (for example one that needs `compile`) stays for the seat run; the early stage runs the cheap steps whose prerequisites are all in the stage. *Alternative:* run all cheap steps early. Rejected: a step that needs the build would build outside a seat.
- **D3. The early stage is the same code.** It runs `run_with_ledger/3` over the early steps with the stage's red stop, so findings, summary and `GATEHOUSE_CHEAP_STOP=0` and `--all` behave as in `stop-a-prepush-at-its-first-cheap-red`; under `--all` or `GATEHOUSE_CHEAP_STOP=0` no early stage runs.
- **D4. A pass is recorded on the tree.** The early stage writes its passes to the same ledger and content key store the seat run reads, so the seat run skips them with no new store. *Alternative:* a separate record. Rejected: it is a second place to go stale.
- **D5. Memory.** The early stage runs inside the account's `prepush.slice` like any prepush; its steps are the ones measured at under 60 s, and none builds.
- **D6. Enforcement.** `testing/FR-1318/S1` to `S4` and `testing/FR-1319/S1` run a fixture gate with stub steps and a held seat in `gates_cheap_before_seat_test.exs`, asserting on the `wait` events and the step start events.

## Reuse record

- `Gatehouse.Gates.Cheap.stage/3` and the stop of `testing/FR-1308`: adopted unchanged for what is cheap and what a red stops.
- `run_with_ledger/3` and the content key store: adopted for skipping passed steps.
- `testing/FR-1314` and `testing/FR-1315` of `let-a-short-proof-pass-a-long-one`: not adopted; withdrawn by its SCR-001.
- `testing/FR-1231` host seats and `testing/FR-1239` order: unchanged.

## Risks / Trade-offs

- [A cheap step that needs the seat's isolation] None is known: the stage runs in the worktree as it does in a seat; the step list shows any that need `compile` and leaves them to the seat run.
- [A seat that frees while the early stage runs] The run takes it only after the stage ends, at most the stage's length (up to 60 s) late; its passes are skipped inside the seat, so a green run costs the same total steps.
- [A stage with no steps measured] It is empty and the run goes to its seat at once, as today.

## Migration Plan

None: no setting is needed. Roll back with `GATEHOUSE_CHEAP_STOP=0` in the host's prepush environment.
