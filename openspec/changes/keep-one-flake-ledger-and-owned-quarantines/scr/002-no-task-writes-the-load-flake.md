# SCR-002: no task or scenario writes the `load` flake that `testing/FR-1083` and design D2 name

Recommended: accept; add scenario S5 and task 1.5 below, which wait for `mix gatehouse.flake` to reach the base, and drop the hypothesis key from D2.

Status: decided
Decision: accepted as proposed (orchestrator, 2026-11-06, standing permission 1); see `## Decision`.

## Trigger

Signature: repeat-gap
Criterion: `testing/FR-1083`, design D2 (row `load`)
Iterations affected: 0 (raised by the lane review of `lane/metrics` at 873435e37)
Cost to date on this criterion: $0.00

## Current text

> A flake SHALL be a `flake` event (`verification/FR-1127`) keyed by the
> test, with its source: the recorder, for a failure under a closure key
> with a recorded pass; the seed-repeat; the load harness; the
> quarantine lane.

Design D2:

> | `load` | `mix gatehouse.flake` reproduces a failure under load | test, hypothesis key |

## Why the loop cannot satisfy it

The requirement names four sources. Tasks 1.1, 1.2 and 2.2 write three
of them (`recorder`, `seed_repeat`, `quarantine_lane`), and S1 to S3 of
`testing/FR-1083` and S2 of `testing/FR-1084` grade them. No task writes
the `load` source and no scenario in `contract.yaml` grades it, so the
change can finish every task with the requirement unmet and no gate
noticing.

The writer cannot be added now either. `mix gatehouse.flake` is task 1.1
of `name-the-load-flakes-and-fix-them-at-their-causes`, which is open:
no `gatehouse_flake` task or test exists on `lane/metrics` at 873435e37.

D2's `hypothesis key` has no source. `testing/FR-1047` gives the harness
a path, `--repeat` and `--load`, and no hypothesis; that change's design
D2 records hypotheses as `Fault-injection:` text under each task, which
an event may not hold (`verification/FR-1128`).

## Fault layer

Task

The requirement is right and the harness is planned; this change's
plan has no task for the fourth writer and its contract no scenario. It
is raised as an SCR, not added directly, because the change is approved
and a new scenario is a `contract.yaml` row.

## Proposed replacement

Add a scenario to `testing/FR-1083`:

> #### Scenario: a failure under load {#testing/FR-1083/S5}
> - **GIVEN** a fixture test that fails when a 50 ms computation takes longer than 60 ms
> - **WHEN** `mix gatehouse.flake` runs it with `--repeat 5 --load 4` and at least one run fails
> - **THEN** one `load` flake names its test key with the runs and the failed runs, and the exit status is the one `testing/FR-1047/S1` gives; a run of a steady test writes none

Add to `contract.yaml`:

```yaml
  - id: testing/FR-1083/S5
    test: test/mix/tasks/gatehouse_flake_test.exs
    app: gatehouse
```

Replace D2's `load` row:

> | `load` | `mix gatehouse.flake` fails a test in one or more of its runs | test, runs, runs failed |

Add a task after 1.3:

> 1.5 When `name-the-load-flakes-and-fix-them-at-their-causes` task 1.1
> is on the base, write `testing/FR-1083/S5` first in
> `packages/gatehouse/test/mix/tasks/gatehouse_flake_test.exs`, over that
> task's fixture; red on the base, where the harness writes no event.
> Then make `mix gatehouse.flake` call `Gatehouse.Tests.Flake.record/3`
> with source `load` once per failing test after its last run. Oracle: a
> writer called per failing run writes two events for a test that fails
> twice and fails S5; a writer that runs only when every run fails writes
> none for S5's fixture and fails it.

## Behavior change?

**NO**

`testing/FR-1083` already requires the load source; the scenario and
the task grade and build what it says. The D2 row loses a field that no
writer and no reader has, and that the harness has no input for. No
event is written today by any `load` writer, so no reader sees a
difference until the task lands.

## Blast radius

coupled
Capabilities affected: testing

Coupled because the writer goes into the task of another change,
`name-the-load-flakes-and-fix-them-at-their-causes`, which this change
already lists in `depends_on`.

## Downstream regeneration required

- [ ] contract.yaml (the S5 row, in `proposed/contract.yaml` until reapproval)
- [x] specs/testing/spec.md (S5)
- [x] design.md (D2's `load` row)
- [x] tasks.md (task 1.5; regenerate, do not hand-patch)
- [ ] tests for `testing/FR-1083/S5`

## Alternatives considered

- Put the writer in `name-the-load-flakes-and-fix-them-at-their-causes`
  task 1.1. Rejected: that change does not depend on
  `record-agent-work-in-one-event-shape` and its event file, and it
  would have to; the dependency already runs the other way.
- Keep the hypothesis key by adding `--hypothesis KEY` to the harness.
  Rejected: it is a new option on `testing/FR-1047`'s command for a
  value nobody reads, and the hypotheses already live under that
  change's tasks with their fault injections.
- Drop the load harness from `testing/FR-1083`. Rejected: a failure that
  only load reproduces is the flake the other three writers miss, since
  the recorder and seed-repeat run without load.

## Decision

Decided 2026-11-06: accepted as proposed (orchestrator, 2026-11-06,
under standing permission 1, since the behavior does not change).
Applied: `testing/FR-1083/S5` added to `specs/testing/spec.md`; D2's
`load` row now reads "fails a test in one or more of its runs" with
test, runs and runs failed, and the hypothesis key is gone; task 1.5
added after 1.3, blocked until `mix gatehouse.flake` is on the base.
The S5 contract row is in `proposed/contract.yaml`, a copy of the
approved `contract.yaml` plus that row, which becomes the contract when
the change is reapproved; the approved `contract.yaml` is unchanged.
The S5 test is written by task 1.5.
