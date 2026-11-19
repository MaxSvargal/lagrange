## Context

At `3cefcaf`:

- `Ops.Gates.list(:prepush)` runs every static step of `checks/0` through
  `all_scope/1` (which narrows only `loop.rehearsal`), then
  `openspec.check --all`, `sobelow` and `deps.audit`, and then the
  `affected` test step. `packages compile alone` (`Runs.packages_compile_alone/0`),
  `boundary.packages` and `gettext` (`Runs.catalogues/0`) are `:writes`
  steps; `openspec.check`, `sobelow` and `deps.audit` are `:reads`.
- `testing/FR-1125` (moved here from `slim-the-docker-tier` task 12.1 on
  2026-11-16, task 2.0, D9) gives `boundary.packages` and `sobelow` a
  per-project input hash and a skip on a recorded pass. `testing/FR-1186` (`cache-a-step-pass-by-its-inputs`,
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
serves the three steps, so task 2.0 (D9) builds it first, and tasks 2.1
and 2.2 put their tests in its `ops/test/gates/static_skip_test.exs`.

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

Implementation note (2026-11-19, task 3.1): `Lanes` had no gate identity, so
the prepush's `affected` step passes `--gate-name prepush` to `mix
test.affected`; `Lanes.affected/2` turns it into the `gate:` option of
`Lanes.run/3`, which reaches `Gatehouse.Tests.LaneTotals.print/7` and
`SerialReport.print_step/5`. Without the flag (precommit, a person's run) the
step prints no totals and five rows. The formatter's events stay in the lane's
VM, so the totals read the lane's ExUnit result line for the test count and
the lane's test files for the modules: the files its arguments name, else
every `test/**/*_test.exs` of its directory, async when the file says
`async: true`.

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

### D9. Skip a static step on a passed input hash (`testing/FR-1125`)

Moved from `slim-the-docker-tier` Decision 13 with task 12.1 (now 2.0) on 2026-11-16.

Both steps get the pass store's existing key form (`testing/FR-003`) over a project's inputs. For `sobelow`: its files outside `test/`, `deps/`, `_build/`, the step's config (`.sobelow-skips.tsv`, the step's `.gatehouse.exs` entry) and the tool version from `mix.lock`, since Sobelow scans only the project's own source. For `boundary.packages`: the same, `mix.lock`, `.boundary.exs` and the files of in-repo path dependencies the project compiles against at runtime (Boundary checks calls into them). A path dependency declared `only: [:dev, :test]` with `runtime: false` enters only through the files the project's `mix.exs` evaluates from it (for example `deps/gatehouse/priv/mix/gate_slot.exs`) and the files of its modules the project's `lib` names, so a gatehouse `lib` change no longer reruns 25 projects (SCR-001). A project whose dependency declarations cannot be read is run. `gates/FR-006` already plans sobelow by changed paths at precommit; this adds the prepush skip.

- Saving: `boundary.packages` 43 to 373 s and `sobelow` 75 to 524 s, mostly skipped on a run touching one to three packages (ESTIMATED 70 to 85 % of each). Sobelow runs beside the suites, so its saving is machine time; boundary's is on the critical path.
- Could miss: an input outside the hash (an environment variable a project reads at compile time, a config file outside the project).
- Closed by: a project with an input the step cannot hash (a path dependency outside the repository, an umbrella) is run; `mix prepush --all` and the keyless full run ignore the skip; a failure or finding never records a pass, as `testing/FR-003` and `testing/FR-924` require.

Evidence: `evidence/static-steps-in-prepush-2026-11-14.md`, moved with the task.

### D10. Per-package edges for the suites (`testing/FR-1124`)

Moved from `slim-the-docker-tier` Decision 12 with task 11.1 (now 2.4) on 2026-11-16.

`affected` needs every build writer today (`stage_needs/2`, `testing/FR-1115`) because `boundary.packages` compiles into the same `packages/<p>/_build/test` the lanes read. `boundary.packages` already compiles packages side by side; it now publishes "package P done" as each finishes, and a lane for package P starts once `compile` and the writers' work on P and its in-repo path dependencies are done. Two processes never compile the same build at once, which is what the whole-step edge protected. D9's skip and this report share `Ops.Gates.Runs.boundary_packages/2`: a package skipped on its hash is reported done at once.

- Saving: most of the 226 s late start, on the critical path (ESTIMATED 150 to 200 s; the remaining wait is the slowest package the first lanes need). On a change that touches `gatehouse`, which 25 of 26 packages depend on by path, D9 skips little, and this edge still lets the first packages' lanes start before the whole step ends.
- Could miss: a lane reading a dependency's build that is still being written (a race, seen as a spurious compile error or a stale beam).
- Closed by: the edge covers path dependencies; a lane whose package graph cannot be read waits for the whole step, as today; the scenario test runs a dependent package against a slow fake writer.

Amended by SCR-005 (accepted 2026-11-19) with three decisions:

- D10a, a compile wait per directory. `Gatehouse.Tests.Lanes.compile_lane_dirs/4` compiles a lane directory once its packages are ready in the build registry, and always before that directory's first lane. A ready directory's lanes start without waiting for the other directories. A directory whose compile fails starts none of its lanes and fails the run with its output (`testing/FR-1229/S4`). Lanes that have already started run to their end.
- D10b, a build registry for the whole VM (`Gatehouse.Tests.BuildRegistry`). The gate opens it before the suites step or any writer starts. It lists each writer that reports per package with the packages that writer will build, so a lane can never miss a writer that has not started yet. A writer marks a package done or failed as it finishes it; a package skipped on its hash (D9) is marked done at once. When a writer ends, it marks every package it still holds: done on a pass, failed otherwise. A directory is ready when every listed writer has marked its package and that package's in-repo path dependencies done. A failed mark starts no lane of the directory. With no registry open (precommit, a person's run) nothing waits.
- D10c, needs. `stage_needs/2` gives the suites step `compile` plus each build writer that does not report per package. `boundary.packages` reports per package and leaves the list. `packages compile alone`, `gettext` and `ash_codegen` stay in it until each reports through the registry.

### D11. A static step whose every project passed ends at once (`testing/FR-1306`)

Moved from `bound-the-prepush-plan-and-stop-it-at-the-first-red` D5 with task 6.1 (now 2.3) on 2026-11-16.

`testing/FR-1125` (`sobelow`, task 2.0) and `testing/FR-1289` (`packages compile alone`, task 2.1) key each project on a hash of its inputs. `testing/FR-1306` adds only the step-level end: when every project is skipped, the step starts no process and is counted with the steps passed earlier (`verification/FR-069`). Task 2.3 builds on tasks 2.0 and 2.1 and does not duplicate them.

Alternative considered: *give both steps `paths:` for the content key of `testing/FR-1186`.* The glob would cover every project's sources, the lock and config, so any change to one project would rerun the whole step. `cache-a-step-pass-by-its-inputs` also leaves `scope:` steps out of its scope.

## Reuse record

- `testing/FR-1125`'s project hash and pass store: built here (task 2.0,
  D9) for `boundary.packages` and `sobelow`, and adopted for two more
  steps.
- The pass store and its key (`testing/FR-003`): reused for D9.
- `gates/FR-006` changed-project sobelow planning: kept for precommit; D9
  adds the prepush skip.
- `stage_needs/2` in `ops/lib/gates.ex`: narrowed by D10 for the suites
  step.
- `Gatehouse.Gates` ledger and `passed_earlier` (`verification/FR-069`):
  adopted for D11's summary count.
- `key-tests-over-the-lock-rows-they-reach`: unrelated to these inputs;
  its lock-row keys stay in D9's hash through `mix.lock`.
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
