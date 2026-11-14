## Context

At `3cefcaf`:

- `Ops.Gates.list(:prepush)` runs every static step of `checks/0` through
  `all_scope/1` (which narrows only `loop.rehearsal`), then
  `openspec.check --all`, `sobelow` and `deps.audit`, and then the
  `affected` test step. `packages compile alone` (`Runs.packages_compile_alone/0`),
  `boundary.packages` and `gettext` (`Runs.catalogues/0`) are `:writes`
  steps; `openspec.check`, `sobelow` and `deps.audit` are `:reads`.
- `testing/FR-1125` (`slim-the-docker-tier`, approved, task 12.1 open)
  gives `boundary.packages` and `sobelow` a per-project input hash and a
  skip on a recorded pass. `testing/FR-1186` (`cache-a-step-pass-by-its-inputs`,
  approved) gives a step that declares `paths:` a content key across
  worktrees. `gettext` already declares `paths:`, but they include
  `packages/*/lib/**`, so a whole-step key misses on every code lane.
- `Mix.Tasks.Openspec.Check` reuses a pass keyed by the whole tree
  (`testing/FR-1172`), and a prepush calls it with `--all`, which skips the
  reuse.
- `Gatehouse.Tests.SerialReport` (`testing/FR-1245`) prints five rows
  (`@step_rows 5`) at a test step's end. `Gatehouse.Tests.Lanes` prints no
  per-lane totals.
- `lagrange-lane-gate` already reads the one-minute load from
  `LAGRANGE_LANE_GATE_LOADAVG` or `/proc/loadavg` against a floor of idle
  cores. `lagrange-verdict` writes the one-minute load in every row.
  `lagrange-prepush` reads no load.
- `packages/lagrange_kernel/test.ceiling` holds `sync 29` with the tail
  `# change: run-the-serial-tests-async`, and the check reports
  `lagrange_kernel: sync 62 > 29`. No change or archive directory of that
  name exists; the name appears only in the ceiling tail and in commit
  messages `a41f8fb25`, `873753e1f` and `39b416f2d`.
- `packages/lagrange_host/test/loop_host_prepush_test.exs` holds 672 lines,
  31 tests and 16 `describe` blocks; `loop_host_checkouts_test.exs` holds
  545 lines, 22 tests and 13 blocks. Both are `async: true`, and ExUnit runs
  one module's tests in order.

## Decisions

### D1. The start wait runs inside the unit, before `mix prepush`

The unit's inline script reads the 5-minute load (the second field of
`/proc/loadavg`; `LAGRANGE_PREPUSH_LOADAVG` for
tests, as `lagrange-lane-gate` takes its path) and waits. Waiting in the
unit keeps the start's "return at once" contract and keeps the seat (D8). The 5-minute load is used, not the
one-minute, because a prepush is a 6 to 15 minute job and the one-minute
load swings with each test lane. The cap on other load is the existing
`coding-loop/FR-413`; a second cap here would act twice on one signal.

### D2. One per-project skip for three static steps

`packages compile alone` and `gettext` call the project hash and the pass
store that `testing/FR-1125` adds for `boundary.packages`, with the step's
name in the key. The starter product's run is keyed on the sorted hashes
of every kernel package and the starter's template. Building it once
serves the three steps, so this change lands after task 12.1 of
`slim-the-docker-tier` and puts its tests in that task's
`ops/test/gates/static_skip_test.exs`.

### D3. `openspec.check` loses `--all` in a prepush, and its checks keep their keys

The prepush step runs `openspec.check` with no argument. Each check of
`Ops.Gates.steps(:openspec_check)` that declares `paths:` is keyed by
`testing/FR-1186`; a check that reads the whole tree (the spec references
read every `lib`) declares none and runs. `mix prepush --all` passes
`--all` through, as `testing/FR-1186` asks.

### D4. Totals as the lane ends; ten rows in a prepush

`Lanes` already knows each lane's modules, their async flag and the test
count from the formatter's events. It prints the totals line when a lane
ends. `SerialReport.step_rows/1` takes the gate: ten for `prepush`, five
otherwise.

### D5. Split by requirement, not by size

Each split module takes whole `describe` blocks of one requirement group,
so a part's name says what it guards (`# protects:`): for
`loop_host_prepush_test.exs` the seat and supersede blocks
(`deployment/FR-317`, `FR-318`), the repository blocks (`FR-294`,
`FR-256/S3`) and the canary and mirror blocks (`FR-256/S1`, `S2`,
`FR-257`); for `loop_host_checkouts_test.exs` the `FR-250` blocks, the
`FR-253` blocks and the `FR-358` block. Shared stubs move to
`LagrangeHost.LoopHostCase`, which both files already import.

### D6. The kernel `sync` row records 62 and is not enforced

Task 5.2 sets the row to the measured count with this change in its tail.
Rationale: enforcing a ceiling contradicts `testing/FR-059`, and a row
that falls whenever a gate writes it is already the ratchet. Decided by the
owner, 2026-11-14 (standing permission 13).

### D7. No cache for `deps.audit`

`deps.audit` runs on every prepush. Rationale: its advisory feed changes
under an unchanged lock, so a cache would hide an advisory published that
day, and its 93 s of excess was contention that D1 removes. Decided by the
owner, 2026-11-14 (standing permission 13).

### D8. A unit that waits on load keeps its seat

The wait of D1 runs after the seat is taken. Rationale: keeping the seat
keeps the queue order of `deployment/FR-386`, and giving it back would
let another proof start on the same loaded cores. Decided by the owner,
2026-11-14 (standing permission 13).

## Reuse record

- `testing/FR-1125`'s project hash and pass store: adopted for two more
  steps.
- `testing/FR-1186`'s content key: adopted for `openspec.check`'s checks.
- `Gatehouse.Tests.SerialReport`: adopted, with a row count by gate.
- `lagrange-lane-gate`'s load reader and its test path variable: adopted
  in shape for the unit's wait.
- `coding-loop/FR-413`: adopted as the cap on other load.
- A cache for `deps.audit`: considered and not adopted (D7).
- Enforcing the kernel ceiling: rejected by `testing/FR-059` (D6).

## Risks / Trade-offs

- [A host never drops under the threshold] → the wait is capped at
  `PREPUSH_START_WAIT` and says it started over load.
- [A hash input is missed and a broken package is skipped] →
  `testing/FR-1187` drops a key that a `--all` run contradicts, and the
  nightly `--all` run reaches every package.
- [Split modules multiply the stub setup] → the stubs live in the case
  module once.

## Evidence

MEASURED 2026-11-14 on the loop host (coordinator's reading of
`prepush-0a76b40c.log`, 15 minutes of wall time, against
`prepush-land3-eb06d70c3.log`): the step times in proposal.md, Why; the
affected step bounded by `loop_host_prepush_test` (87 s) and
`loop_host_checkouts_test` (69 s); the budget line CPU-bound. MEASURED
2026-11-14 in this repository: the kernel sync count of 62 by
`mix run` over `Gatehouse.Tests.SuiteChecks`; the module sizes by
`wc -l` and `grep -c`; the code facts in Context by reading the files.
Records: `docs/agents/measurements.md`.
