## Context

`Gatehouse.Gates.Overload.apply/4` reruns every failed result whose load
reached the ceiling (`overload?/3`, line 81). `rerun/3` picks a seat and
runs `mix gatehouse.step NAME --all` locally (line 237) or the request
`%{"kind" => "step:" <> name}` on a remote seat. `mix gatehouse.step` runs
the step and the steps it needs first, and `--all` turns the suites step's
selection into every test file.

The suites step (`suites: true`, `affected` in `ops/lib/gates.ex:224`) runs
`Gatehouse.Tests.Lanes`. A failed lane's tests are rerun alone up to three
times (`retry_failures/5`, `testing/FR-1006`); a test that fails in a rerun
is `{:fails_alone, _, _}` and stops the reruns (`testing/FR-1302`). A lane
that ends without named failed tests (an ExUnit timeout, a crash) or with
more than ten failures is not rerun alone. Today none of this reaches the
step's `Gatehouse.Result`, only its text.

`testing/FR-1378` (approved, not landed) makes `affected` load-sensitive,
so it keeps the rerun. This change works inside that rerun.

## Evidence

MEASURED 2026-11-20, dev1 `~/loops/logs/prepush-*.log`, the 60 newest
(read only, copied to a scratch directory and parsed by a script that
reads the step summary table and the overload lines):

| run | first run | rerun | rerun result | fails alone in first run |
|---|---|---|---|---|
| 22c3a8db | 2103 s | 1387 s | red | yes |
| b335cd8f | 1378 s | 1471 s | red | yes |
| b3ea9d09 | 882 s | 1094 s | red | `serial_targets_test.exs:37`, `:51` |
| f5bd96f0 | | | red | `serial_targets_test.exs:37` |
| da3592af | | | red | `serial_targets_test.exs:51` |
| 3c278fa4 | | | red | `config_keys_cover_reads_test.exs:31` |
| f826eb4a | | | red | `package_tmp_dir_run_test.exs:16` |
| 38c7aaae | | | red | `async_modules_test.exs:26` |
| 4874d2b3 | | | red | `runtime_config_test.exs` |
| e9f15dd8 | | | red | `loop_serve_edge_test.exs:180` |
| 42aed60e | | 1725 s | green | none; item `ops-r2+1` timed out |
| 3ee1828e | | 2292 s | green | none; item `gatehouse_openspec-r1` timed out |

18 reruns, about 8000 s in all, at loads 26 to 138 against ceiling 24; 14
red again. Empty cells were not read for this table. Task 1.1 recounts
every row from the logs before any code changes.

MEASURED 2026-11-24 by task 1.1, in place of dev1 (off limits to the
lane): the prepush logs of the current CI host, host 217, as kept on the
owner's Mac in `~/.claude/orchestrator/prepush-lagrange-gates-*.log` (9)
and `prepush-axonn-*.log` (20), all of 2026-11-22 and 23, read only. A
"fails alone" cell counts the step's own `fails alone:` summary line
before its red, which is what `"fails_alone"` (D1) carries; lane lines of
tests that the main-failures ledger or a base finding takes out do not
reach it.

| log | step | seat, load/ceiling | first run | rerun | rerun result | fails alone in first run |
|---|---|---|---|---|---|---|
| lagrange-gates-1123k | affected | 397393.fornex.cloud, 33.5/24 | 404 s | 239 s | red | `lanes_stop_queue_test.exs:72`, `:91`, `:105`, `:125`, `:141` |
| lagrange-gates-1123l | affected | 397393.fornex.cloud, 26.85/24 | 247 s | 907 s | red | none; `ops-r0+1` failed, 41 items not started |
| lagrange-gates-1123r | affected | 397393.fornex.cloud, 32.41/24 | 407 s | 915 s | red | none; `ops-r1` failed, 35 items not started |
| axonn-1123e | affected_platform | 192.168.0.152, 27.78/14 | 2691 s | 1159 s | green | none; red on a stale main-failures row |
| axonn-1123f | affected_platform | 192.168.0.152, 29.85/14 | 2668 s | 1145 s | green | none |
| axonn-1123f | affected_product | 192.168.0.152, 29.85/14 | 2296 s | 280 s | green | none |
| axonn-pin-1123f | affected_platform | 397393.fornex.cloud, 29.23/24 | 4050 s | 795 s | red | none; 4+ machine-global items failed |
| axonn-pin-1123f | affected_product | 397393.fornex.cloud, 29.23/24 | 3214 s | 774 s | red | Axonn tests (beam_prewarm_config_test line 42, composed_method_test line 72 and more) |
| axonn-gw-local-1123 | affected_platform | 192.168.0.152, 39.18/14 | 3347 s | stopped (SIGTERM) | none | Axonn tests (storefront_journey_docker_test line 67 and more) |
| axonn-pin-1123g | affected_product | 397393.fornex.cloud | 1293 s | not reached (exit 143) | none | Axonn tests (client_reporters_test line 80 and more) |

8 suites-step reruns ran to their end, 6214 s in all: 5 red again (3770 s),
3 green (2584 s). The 2 with a `fails alone:` line in the first run were
both red again and cost 1013 s, which `testing/FR-1422` saves; 2 more such
reds were cut off before their rerun ended. Every green rerun had no
`fails alone:` line, so no green flip of these logs is lost to the change.
The other overload reruns were of steps that are not the suites step:
`source_rules` (lagrange-gates-1123r, 280 s, rerun 181 s red; load-steady
under `testing/FR-1378`) and Axonn's `test_system` (axonn-pin-1123g).

## Goals / Non-Goals

**Goals:** a red that a test failing alone proved costs no rerun; a rerun
costs the work that did not pass, not a whole suite.

**Non-Goals:** those of the proposal.

## Decisions

**D1. The verdicts go into the result, not the text.** `Lanes` puts two
keys into the suites step result's `stats`: `"fails_alone"` (the test
names that failed alone) and `"not_passed"` (the test files of its failed
and not-started items). `Overload` reads `stats`. The alternative, reading
the step's output for "fails alone", couples the rerun to report wording
that `testing/FR-1062` is about to change.

**D2. The rerun names its files.** A rerun of the suites step runs `mix
gatehouse.step NAME --files F1,F2,...` locally, and the remote request
gains `"files"`. `--files` replaces the step's selection with exactly those
files and is refused for a step that is not a suites step. The needed
steps still run first, as `mix gatehouse.step` does today. On the same tree
their passes are cached, so they cost seconds. Alternative: rerun without
`--all` and let the pass store narrow the selection. Rejected: a remote
seat has its own pass store, which does not hold the first run's passes.

**D3. A proven red skips the rerun and the wait.** The check runs in
`apply/4` before `rerun`, so a skipped red never takes a part of the
shared wait of `testing/FR-1379`. It is reported like a load-steady red
(`testing/FR-1378`): failed, with its load, its ceiling and the reason.

**D4. No files means today's rerun.** When `"not_passed"` is missing (a
step from an older Gatehouse or a product's own suites step), the rerun
keeps `--all`. That covers every result the code cannot read.

## Reuse record

- `Gatehouse.Gates.Overload` (`testing/FR-1349`): its seat pick, wait,
  `finish/5` and `step_overload` event are reused. Only the check before
  the rerun and the argv change.
- `Gatehouse.Tests.Lanes.retry_failures/5` and its `{:fails_alone, _, _}`
  status (`testing/FR-1006`, `testing/FR-1302`): they already know which
  tests failed alone, so D1 adds no new rerun.
- `Gatehouse.Result.stats`, which already carries `load_max` and
  `ceiling`: the place for D1's keys.
- `Gatehouse.HeavyRun.Remote.run/2`: its request map takes one more key.
- `Gatehouse.Tests.Affected.select/3`: considered for the narrowing (its
  default selects files with no recorded pass) and not used, for D2's
  reason.

## Enforcement

`testing/FR-1422/S1` to `S3` in
`packages/gatehouse/test/gatehouse/gates_overload_scope_test.exs` run in
every gate that selects Gatehouse. The measurement in task 3.1 checks the
Metric.

## Risks / Trade-offs

- [A test fails alone because of load and the red is then not rerun] →
  That is the verdict of `testing/FR-1006` today, and the gate already
  fails on it under the ceiling. This change only stops spending a second
  suite to confirm it. Load flakes that fail alone are named by
  `name-the-load-flakes-and-fix-them-at-their-causes`.
- [The rerun on another seat misses a file the first run did not pass] →
  D1 collects the not-started items' files too, and S2 checks that no
  other file ran.

## Migration Plan

None. The keys are new and optional (D4); rolling back the change restores
`--all`.
