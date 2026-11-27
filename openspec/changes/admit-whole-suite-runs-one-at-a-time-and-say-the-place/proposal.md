## Why

On 2026-11-24 several whole-suite gate runs on the check host (32 cores)
waited for the load to fall, were admitted in the same minute, and ran
together: the load reached 173 and 198, a gatehouse test with a timing bound
failed (`packages/gatehouse/test/gatehouse/step_rows_test.exs:40`,
`first < 200`, got 280), and a whole RESHER suite outran its 600 s client
timeout. The measurements are in design.md, `## Evidence`.

Three gaps in the code on main let that happen, each already half-covered by
an approved change that this one extends instead of repeating:

- The door still decides by the load at the moment a client knocks
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:666-679`).
  Approved `deployment/FR-533` (detached) and `deployment/FR-560` (attached
  with `--wait`) move the wait into the heavy queue, which admits in arrival
  order, but neither is built (0 of their tasks done) and neither counts a
  whole-suite run apart from a small one. A heavy queue seat count of 2
  (`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:152`)
  is a fixed figure, not one drawn from the host's cores, and a RESHER
  whole-suite `precommit` is a light gate that takes no seat at all: the
  light path never enters the queue
  (`packages/gatehouse/lib/gatehouse/heavy_run/route.ex:72`).
- The one pool a light gate does use hands out machine slots to the test lanes
  of every run, so two whole suites run side by side and each lane waits on
  the other's (`packages/gatehouse/lib/gatehouse/heavy_run.ex:236`,
  `packages/gatehouse/priv/mix/gate_slot.exs:19`).
- A refused or waiting client sees no place and no estimate. The queue prints
  `heavy run ID: queued` and nothing after it
  (`packages/gatehouse/lib/mix/tasks/gatehouse.heavy.ex:152`), so a client that
  cannot tell whether it is first or tenth starts a second run or retries by
  hand.

A fourth gap is in the tests. `packages/gatehouse/test/test_helper.exs:25`
isolates the gate's load reading from the machine, which is right for gate
logic, but a test that asserts a wall-clock bound still reads the machine's
real speed. Twelve assertions in 8 files of `packages/gatehouse/test` bound a
duration by a fixed number. Approved `scale-test-waits-by-the-host-load`
(`testing/FR-1484` to `FR-1486`) scales the waits of a product's tests through
the test kit; it does not reach these bounds, which the kit's `Load` module
does not see.

## What Changes

- **`testing/FR-1518`: a whole-suite run waits its turn, one at a time per
  `cores div 24` seats.** A test selection that reaches at least 80% of a
  product's test files (a `prepush` always) takes a ticket of kind `suite` in
  the host's heavy queue before its test lanes start. The host's whole-suite
  seat count is `max(1, cores div 24)`, so 32 cores run one at a time and 64
  run two. A whole-suite run of any product counts against the one figure.
  The steps before the lanes (compile, format, checks) run without waiting.
- **`testing/FR-1519`: the client gets its place and an estimate.** A queued
  run prints `heavy run ID: place P of Q, estimate S s` when it queues and each
  time P changes, at most once every 30 s. `mix gatehouse.heavy status ID`
  prints the same line. The estimate reuses
  `Gatehouse.HeavyRun.Route.finish/4`: the held runs' remaining time plus the
  runs queued before it, from the seat's duration history.
- **`deployment/FR-574`: an attached whole-suite claim waits by default.** An
  attached `lagrange-lane-gate REPO prepush` waits in the queue without
  `--wait`; the heavy-run router, which reads exit 75, passes `--refuse`. The
  converge sets the host's whole-suite seat count from its cores
  (`lagrange_loop_whole_suite_cores`, 24).
- **`testing/FR-1520`: a timing-bound test reads the host's load.** A test
  helper `LoadBound` in `packages/gatehouse/test/support` reads the machine's
  real load, not the override, and widens a bound by `clamp(load per CPU, 1,
  8)`; at a factor of 4 or more the tests tagged `:timing` are excluded with a
  line naming the load. The eight files adopt it.

## Non-Goals

- Changing the order of the queue, its seat records, its starvation age or
  its load ceiling: `testing/FR-1239` to `FR-1241`, `testing/FR-1348` and
  `testing/FR-1408` stand.
- The one seat of `admit-every-gate-run-through-one-seat` (`gates/FR-056`).
  If it is built, the whole-suite seat count becomes its CPU capacity and
  this change's ticket kind folds into its seat.
- Routing a run between hosts (`testing/FR-1347`).
- Scaling the waits of a product's own tests: `scale-test-waits-by-the-host-load`.
- Lowering a test's bound below what an idle host needs. Factor 1 runs every
  bound as written.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1518` to `testing/FR-1520` (added).
- `deployment`: `deployment/FR-574` (added).

## Impact

- `packages/gatehouse/lib/gatehouse/tests/lanes.ex`: the ticket before the
  lanes of a whole-suite selection.
- `packages/gatehouse/lib/gatehouse/heavy_run/queue.ex`: kind `suite`, place
  and estimate, the seat count from cores.
- `packages/gatehouse/lib/mix/tasks/gatehouse.heavy.ex`: the place line and
  `status ID`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`:
  the default wait of an attached `prepush` and `--refuse`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml`: the
  cores per whole suite.
- `packages/gatehouse/test/support/load_bound.exs` (new),
  `packages/gatehouse/test/test_helper.exs` and the eight test files.
- Hosts: a converge of the loop host role.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Whole-suite runs holding the lanes of the check host together | 2 or more at once (load 173 and 198 on 2026-11-24) | 1 per 24 cores |
| Gatehouse tests red on a timing bound at load over 2 per core | 1 seen (`step_rows_test.exs:40`), 12 bounds fixed | 0 |
| Clients that retry by hand for lack of a place | 27 hand retry loops in the draft of 2026-11-22 | 0 |
