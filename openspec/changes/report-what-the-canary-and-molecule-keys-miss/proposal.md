## Why

`speed-up-the-dev-loop` moves two checks out of the push to make it
fast, and each leaves a way to be silently wrong.

- **A canary that never reports looks like a canary that passed.** Its
  Decision 6 runs the non-blocking canary after the push, detached from
  the hook, and the next `mix prepush` prints the last landed head's
  ledger row. If the detached run is killed (a laptop lid, a reboot, an
  out-of-memory kill) or never starts, there is no row, and the next
  gate prints nothing. Nobody learns the products were never built at
  that head.
- **A keyed Molecule pass can be wrong for weeks.** Its Decision 7 keys
  each Molecule file over the files its scenario reaches through
  `LagrangeHost.Molecule.reaches/3`, so a pass holds until one of them
  changes. A dependency the closure misses (a role pulled in by a
  variable, a template read by a filter plugin, a base image tag that
  moved upstream) changes the outcome without changing the key, and the
  stale pass holds until a person happens to run the scenario.

## What Changes

- **Absence is a canary result (`gates/FR-004`).** The hook writes a
  push record (head, time, canary pid and start time) before it starts
  the canary. The next `mix prepush` reports the newest landed head's
  canary in one of three ways: its recorded result as
  `testing/FR-295` says, `canary: running for SHA (pid N, started
  TIME)`, or `canary: warned: no canary result for SHA` in yellow with
  the command `mix lagrange.canary --after-push SHA`. The gate's own
  `canary` row says `warned` naming the head. None fails the push.
- **A periodic full Molecule run (`gates/FR-005`).** After the canary,
  under the same heavy-run hold, the background run after a push runs
  every Molecule file with no keys when due: every 10th landed head or
  24 hours after the last full run, whichever comes first, and always
  when none is recorded. A file whose current key holds a pass and
  which fails is a contradicted pass: it is printed with its key's
  inputs, its pass is removed so the next gate runs it, and a
  `molecule_full` ledger row says `warned`. The next `mix prepush`
  prints the contradictions, and warns when no full run has completed in
  48 hours. `mix lagrange.molecule_full [SHA]` runs it on request.

Both amend `speed-up-the-dev-loop` by addition: Decision 6 gains the
absent result, Decision 7 gains the backstop. Neither changes a
sentence or scenario of `testing/FR-295` or `testing/FR-1072`, so they
are new requirements in a change that depends on that plan, not a
modification of its text or an SCR against it.

## Non-Goals

- Making the canary or the full run block a push. Both stay after the
  push, as Decision 6 chose, and only report.
- Restarting a canary that died on its own. The gate offers the command;
  a person or an agent runs it, since a restart from inside a push gate
  would put the canary's whole run back in the push.
- Widening the Molecule key itself. A contradicted pass names the file
  and its key's inputs so a person can widen the closure in a change of
  its own; the backstop does not guess which input was missed.
- A scheduler or daemon. The full run is triggered by a landing; with no
  landing in a day, nothing changed in the tree and the next landing
  finds it due, and the 48-hour warning catches a machine that stopped
  pushing.

## Metric

- Landed heads with no canary result and no line saying so: possible
  after `speed-up-the-dev-loop`; target 0.
- Age of the oldest uncontradicted keyed Molecule pass: unbounded after
  `speed-up-the-dev-loop`; target at most 10 landings or 24 hours.

## Risks and decided questions

- **Q1. What N and what period for the full run?** Decided by the
  orchestrator, 2026-11-06: every 10th landing or 24 hours, whichever
  first. The day bound governs on a quiet day and the count on a busy
  one, so at most a day's or ten landings' changes pass between full
  checks, whichever is less. The full run's length is not measured; task
  1.3 measures it and sets N so a busy day's full runs stay under one
  hour of heavy-run time.
- **Q2. Should the absent canary write the canary's own ledger row?**
  Decided by the orchestrator, 2026-11-06: no. Only the gate's `canary`
  step row says `warned`, so a canary started later by the offered
  command still writes the head's row and the next gate prints the real
  result.
- **Q3. Which head is "landed"?** Decided by the orchestrator,
  2026-11-06: the newest push record whose head
  `refs/remotes/origin/main` contains, so a push that never landed is
  never reported as missing a canary.
- Risk: a flaky Molecule scenario reads as a contradicted pass. Removing
  its pass costs one rerun at the next gate, which then shows whether it
  flaked; the quarantine tier owns flaky files.
- Risk: the full run holds the heavy-run lock for a long time after a
  push. It runs only when due, and a landing waiter is served first
  (`share-the-machine-between-heavy-runs-and-agents`); the full run
  takes the lock as class `run`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates` (created by `split-the-testing-capability`, or by this change
  if it archives first): adds `gates/FR-004` and `gates/FR-005`.

## Impact

- `.githooks/pre-push`: writes the push record before starting the
  background run. A protected path: the edit goes through the person's
  approval.
- `lagrange_ops`: `ops/lib/canary.ex` and
  `ops/lib/mix/tasks/lagrange.canary.ex` gain the push record, the
  three-way report, and the full run after the canary;
  `ops/lib/mix/tasks/lagrange.molecule_full.ex` is new. The tests
  `ops/test/canary_absent_test.exs` and `ops/test/molecule_full_test.exs`
  run in this app.
- `packages/gatehouse`: removing one pass from a tier's store, if the
  store has no such call yet.
- `docs/agents/gates.md`: the two new lines a prepush can print.

## Consumers

- RESHER, Axonn, Reelsberry: none. The canary and the Molecule tier are
  Lagrange's own; products keep their gates. Escape hatch:
  `GATEHOUSE_MOLECULE_FULL_EVERY` sets the landing count.
