## Why

A failed `precommit` costs the loop host far more than a passing one, and
most of that time is spent after the gate already knew it was red.
MEASURED 2026-11-14 on the loop host (`gate_run` events of
`lagrange_loop_dev1`, recorded since 2026-11-13 13:15 UTC, so the window is
about 27 hours; queries in design, Measurements):

- 175 failed precommit runs, median 2358 s, p90 5156 s, 124.4 h in all;
  253 passed runs, median 349 s, p90 901 s, 33.3 h in all. Failed runs
  took 3.7 times the hours of the passing ones.
- Of the 92 failed Lagrange runs, 78 went red first in a static step:
  `tree_guards` 28, `format` 27, `boundary.packages` 15, `source_rules` 8.
  Those 78 runs took 76.8 h of wall, 53.9 h of it after their first red.
- The 27 runs that went red first in `format` were red after a median of
  1.8 s of that step (at most 24.6 s) and then ran on for 4730 s on average,
  35.5 h in all. Run 252 (5729 s) failed `format` in 0.8 s, then ran
  `prompt_names` 5068 s, `source_rules` 4345 s, `registries` 4316 s and
  `tree_guards` 3650 s side by side. Run 3787 logged
  `red: format failed after 20.6s; the gate goes on` and ended 6237 s later.

The runner is built to go on. `Gatehouse.Gates.run/2` blocks a step only
when a step it `needs` failed; `after:` orders starts and ignores the
outcome; `verification/FR-044` asks every step to run and every failure to
be reported in one run, and `report-every-failure-in-one-run` keeps a loop
run going after a failed lane (`gates/FR-019`). In Lagrange's list only
`compile` is needed by the static steps (`Ops.Gates.fan_out/1`), so a
format red holds back nothing. `platform/FR-050/S2` ("the runner stops at
the first failing step") is the release setup runner, not the gate runner,
and does not apply.

The static steps are slow because they share a loaded host, and each also
walks the tree on its own. In run 3876 eight steps ran side by side for
82 to 93 s each (`prompt_names` 92.9, `dead_paths` 83.5, `quarantine`
82.7, `text` 81.9); in run 3149 the same eight took 1.1 to 8.6 s. Each step
runs in its own `Task`, and `Gatehouse.SourceCache.memoized/1` makes a new
memo per process, so every step lists and reads the files again.

The coder's own diff causes the format reds. 27 Lagrange runs and 3 RESHER
runs failed on `mix format --check-formatted`; the loop runs the gate
straight after a turn (`Lagrange.Loop.Runner.checked/7`), and the plugin
hook that formats an edited file (`verification/FR-1161`) does not run in
the loop's agent CLI.

## What Changes

- **A cheap tier runs first and a red there stops the gate**
  (`testing/FR-1292`, and `verification/FR-044` modified). A step marked
  `tier: :cheap` runs before every other step; every other step needs all
  cheap steps. When one cheap step fails, the run reports every cheap
  finding, ends each later step as skipped naming the cheap steps that
  failed, and exits non-zero. Membership is measured: a cheap step has a
  median wall at most 15 s on an idle reference run. `--all` keeps its
  meaning (whole tree); `GATEHOUSE_TIERS=off` runs every step as today.
- **The static steps share one file index per gate run**
  (`testing/FR-1293`). The listing of `testing/FR-1055` is extended to the
  file bytes and content hashes: one run-wide memo, joined by every step's
  process, reads each listed file at most once per run.
- **The loop formats the coder's changes before the gate**
  (`coding-loop/FR-452`). After a turn and before the gate check, the
  runner runs the product's `mix format` on the Elixir files the turn
  changed, and records how many files it rewrote. A format failure is left
  for the gate to report.

## Already Covered, Not Repeated

- `fail-a-gate-in-seconds-on-a-missing-input`: the preflight of inputs
  before the first step (`testing/FR-1236`), the `shebang_mode` step
  (`FR-1237`) and the first red printed at once (`FR-1238`). This change
  comes after the preflight: the cheap tier checks code, not inputs.
- `scan-the-repository-once-per-gate-run`: one `git ls-files` and one diff
  per run (`testing/FR-1055`), the `text` prefilter (`FR-1056`). This change
  extends that listing; it does not restate it.
- `schedule-gate-work-by-measured-cost`: the order of steps by failure rate
  over duration (`testing/FR-1219`). The order applies inside each tier.
- `bound-the-schedulers-of-gate-and-test-vms` and the draft
  `set-the-vm-scheduler-flags-through-the-host-role`: the cost of each VM on
  a shared host.

## Non-Goals

- Cancelling a step that is already running. A red in a tier holds back the
  next tier; steps of the same tier finish and report.
- Fail-fast inside a tier. Every cheap finding is reported at once.
- RESHER's test cost. 59 of RESHER's 83 failed runs reached the `test
  --stale` task of its `mix precommit` alias, which ran about 4000 tests
  (2560 s of wall on average) and took 42.0 of the 43.9 h; that is test
  selection, named in design, Open Questions, not a tier.
- Changing what any step checks, its findings or its fix.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1292` and `testing/FR-1293`.
- `verification`: modifies `verification/FR-044`.
- `coding-loop`: adds `coding-loop/FR-452`.

## Impact

- gatehouse: `Gatehouse.Step` gains `tier`; `Gatehouse.Gates` (`waits/1`,
  `settle/3`) makes the later tiers need the cheap steps;
  `Gatehouse.SourceCache` gets a run-wide memo; `Gatehouse.Steps` and
  `Gatehouse.Preset` mark the cheap built-in steps.
- lagrange_ops: `Ops.Gates` marks its cheap steps.
- lagrange_loop: `Lagrange.Loop.Runner.checked/7` formats before
  `run_check/2`.
- RESHER: its `ResherGates.LoopGates` bridge runs its whole `mix precommit`
  alias as one step, so the tier reaches it only when the bridge splits the
  alias into steps; its loop gets the pre-gate format with no change.
- Metric: see design, Thresholds.
