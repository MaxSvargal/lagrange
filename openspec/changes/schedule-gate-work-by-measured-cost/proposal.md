## Why

On 2026-11-12 the owner asked for heavy gate work to leave the workstation and, where it can, to leave product gates for the platform's own tests, scheduled by best practice. Today the gates schedule by position and by count:

- Steps start in list order, each after the one listed before it, unless `after: []` (`packages/gatehouse/lib/gatehouse/gates.ex:55-87`). Nothing orders steps by how likely they are to fail or how long they take. Result rows hold `seconds` and `peak` (`packages/gatehouse/lib/gatehouse/result.ex:3`) but the verdict record keeps only the failed steps and their first finding (`packages/gatehouse/lib/gatehouse/verdicts.ex:2-12`), so no gate has its own history to order by.
- Files of one lane are packed longest-first (`packages/gatehouse/lib/gatehouse/tests/affected.ex:286-300`), but the lane count is a table setting (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:785-787`), a file is the smallest unit, and each lane directory is packed on its own.
- Admission counts jobs: gate slots are loopback ports, sized by `min(cores / 4, free GiB / per_slot)` (`packages/gatehouse/priv/mix/gate_slot.exs:60-71`), heavy runs are seats (`packages/gatehouse/lib/gatehouse/heavy_run.ex:1-18`) and test lanes are slots (`heavy_run.ex:79-103`). Three pools, each counting jobs, none knowing what a job costs. The memory a unit takes is known (`Gatehouse.Budget.cost/1`, `packages/gatehouse/lib/gatehouse/budget.ex:154-159`) but is used to size a run, not to admit one.
- The loop lands one branch at a time and grades each rebased head with the finish gate (`packages/lagrange_loop/lib/lagrange/loop/land.ex:2-12`, `:30`). A lost swap grades again. With several lanes ready, every lane pays a whole prepush.
- A push gate runs the whole suite (RESHER: `cmd mix test` at `/Users/maxsvargal/Documents/Projects/resher-wt/land-1112c/mix.exs:256`; `test --stale` is the precommit form, `:232`).
- RESHER's gates carry three shell tests of hook behaviour twice, in `precommit` and in `prepush` (`mix.exs:228-230` and `:252-254`). Those hooks come with the platform; a product re-proves them on every commit.

## What Changes

Six requirements in `testing`, each a rule a gate follows and a measurement that proves it paid:

1. Steps ready together start in the order of failure rate over duration, from the gate's own history.
2. One pack of the run's test files, longest-first, across the host's workers, splitting a file that alone outlasts the ideal share.
3. Admission by a memory and core budget, one ledger per host, shared by gates, heavy runs, lanes and loop sessions.
4. A landing queue that proves several lane heads in one prepush and bisects on red; batch size from the recent red rate.
5. `precommit` runs only the tests the diff can reach by the compiler's dependency graph; the full suite runs in the queue's prepush and on the host.
6. Platform-behaviour steps in a product gate move to platform tests that run once per platform commit; the product keeps a thin contract check. The RESHER steps that qualify are named in design D6.

## Note on the three read-only-steps changes

`run-the-gate-steps-beside-the-suites` (`testing/FR-1115`), `run-the-read-only-gate-steps-side-by-side` (`testing/FR-1116`) and `run-the-read-only-gate-steps-beside-the-writers` (`testing/FR-1117`) were asked to be merged into one draft. They are not drafts: each has an approved `contract.yaml` at its root, status `in-progress`, and ticked tasks, and they are one dependency chain where each requirement refines the last, not duplicates. Approved text is not edited, so they are left unmerged and unchanged. A person can decide whether to fold them into one record when the chain is archived. This change builds on all three: the order of requirement 1 applies to steps they let run together.

## Non-Goals

- Changing what any step checks, the summary order, the exit code or the pass record (`_build/prepush.passed`).
- Moving a product's own rules (cleanroom, dashes, coverage, mutants, sobelow, `deps.audit`) to the platform.
- Remote workers on other hosts: requirement 2 and 3 end at the host.
- A queue for the person's approvals.

## Impact

- `packages/gatehouse`: `Gatehouse.Gates` (order), a step history file beside the verdict record, `Gatehouse.Tests.Affected`, `Gatehouse.Tests.Lanes`, `Gatehouse.GateSlot`, `Gatehouse.HeavyRun`, `Gatehouse.Budget`.
- `packages/lagrange_loop`: `Lagrange.Loop.Land` and the queue that feeds it.
- A platform test suite and a contract-check task for products.
- RESHER: `mix.exs` aliases `precommit` and `prepush`, changed by RESHER's own change after the pin moves (read-only here).
- Metric: wall time of `mix precommit` and `mix prepush`, time to first failure, makespan of the suites, prepush runs per landed head. Each requirement's measurement task records `MEASURED <date>`.
