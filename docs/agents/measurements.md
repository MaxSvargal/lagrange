# Measurements

The runs and incidents behind the rules in the other pages, kept apart so a
reader who wants the rule reads the rule first. Each names the section it
backs; the full records are in
[`docs/measurements/2026.md`](../measurements/2026.md) under the same
headings, or in the change a pointer names.

A product's own suite figures live in that product's copy of this page.

## From [`testing.md`](testing.md)

### A shared `_build` ("Pick the run, not the suite")

MEASURED 2026-09-17: another checkout's recompile rewrote all 514 of an application's beams in the middle of a run, which failed 5 tests with `{:error, :beam_lib, {:file_error, ..., :enoent}}`; the same run on a cloned `_build` was green.

### A test that did not earn `:soak` ("Tiers")

MEASURED 2026-09-11: `Lagrange.Storage.Workspace.RepositoryGrowthTest` spent 68.7s of a 360.5s run priming a thousand checkpoints. Git wrote a constant 16.23 KiB per checkpoint, so the module reads that rate in two windows, 10.3s, instead of earning `:soak`. Full record: `2026.md`.

### Package suites under load ("Tiers", `:benchmark`; `testing/FR-1025`)

MEASURED 2026-11-05 on 14 cores at load average 8 to 60: two wall-clock bounds missed with nothing wrong and moved to `:benchmark`; preloading the engine suite's 7894 modules took 5 s and ended code-server timeouts; one parse per file cut the `platform/FR-067` walk from 104.6 s to 15.6 s; the `verification/FR-075` archive property fell from 2.7 s to 0.9 s alone; the engine and kernel suites passed 20 seeded runs each. Records and seeds: `openspec/changes/keep-the-package-suites-honest/design.md`, "Measurements".

### Gate steps and the Rust question (`testing/FR-1055`)

MEASURED 2026-11-05, load average 7 to 10 on 14 cores: `mix precommit --all` took 114.5 s (median of 3), 107.3 s of it `boundary.packages`; at load 17 to 30, `git` processes took 15.1 of `source_rules`' 23.9 s. No heavy step is CPU-bound in Lagrange's code past a content cache, so none pays to rewrite in Rust. Tables: `openspec/changes/scan-the-repository-once-per-gate-run/design.md`.

### A no-op root compile (`testing/FR-1053`)

MEASURED 2026-11-05, load average 18 to 31: a no-op `MIX_ENV=test mix compile` fell from 9.26 s wall and 10.34 s CPU to 1.71 s and 3.68 s (median of 3). Table: `openspec/changes/keep-a-no-op-compile-from-rewriting-the-build/design.md`.

### The boundary step without forced compiles (`testing/FR-1054`)

MEASURED 2026-11-06, load average 53 to 59: `mix gatehouse.step boundary.packages` on a current build fell from 235.40 s (every package forced) to 72.65 s (median of 3), the same findings. Table: `openspec/changes/check-boundaries-without-recompiling-every-package/design.md`.

### The package surface scan from cached facts (`testing/FR-1052`)

MEASURED 2026-11-05, load average 17.5 to 20.4: a warm `Gatehouse.PackageSurface.main/2` run fell from 12.77 s wall and 17.64 s VM CPU (load 12 to 17) to 2.92 s and 3.57 s (median of 3), the same findings. Table: `openspec/changes/cache-the-package-surface-scan-by-content/design.md`.

### The browser the driver asked for ("Tiers")

MEASURED 2026-09-15: a `playwright 1.63.0` pin wanted Chromium revision `1243` while the registry held `1228` and `1234`, and the suite failed a product assertion instead of naming the missing executable. The registry directory is `chromium_headless_shell-1243` (`browsers.json` says `chromium-headless-shell`), a different download from headed Chromium. Full record: `2026.md`.

### The `:real_schemas` sweep ("`async:` and the sandbox")

MEASURED 2026-09-03: 104 of 107 tagged modules lost the tag; the per-test sweep is 20ms, 10.4s across 509 sweeps, 9% of the run. Full record: `2026.md`.

### Leaked containers and volumes ("Clean up what escapes the transaction")

MEASURED: four sandbox containers up 18-19 hours, and 177 dangling Postgres volumes at 11.40 GB, because `container_delete/2` is `docker rm`, not `docker rm -v`.

## From the engine (`agents/FR-469`)

### Per-step overhead

MEASURED 2026-10-16 with `packages/lagrange_engine/test/bench/flow_overhead.exs`: flows cut a five-stage tool pipeline from 97-103 to 45.65 ms per step; pure steps cut inserts 2.6x and jobs 5x, not wall time. Wall time is load-bound: compare it only between back-to-back runs. Table: `2026.md`.

## From the commit gate (`testing/FR-1033`)

### What stays in front of a commit

MEASURED 2026-11-05 in the lane worktree of `hand-back-a-lane-after-a-trial-merge`, load average 46 to 55 from parallel lanes on the same machine.

| What runs before the commit | Wall time |
| --- | --- |
| `mix precommit` before the change (the step times of one run, summed) | 222 s |
| `mix gatehouse.step readonly` as the hook runs it | 33.8 s, 37.3 s |
| the same with `MIX_ENV=test` already set (no gate-env re-run) | 16.2 s |
| `mix gatehouse.step test_integrity` as the hook runs it | 30.3 s |

Each guard's own work is under 1 s (`readonly` took 0.1 s inside the gate); the rest is booting `mix` twice per step under that load. The background job runs the rest of the gate after the commit.

The proposal's metric, foreground gate time per lane-hour (9.68 of 30.35 lane-hours before), needs the next wave's transcripts and the same scripts; it is not measured yet.

### The formatting hook (`verification/FR-1101`, "Commit" in [`gates.md`](gates.md))

MEASURED 2026-11-06, load average 4 to 6, warm build: gatehouse's `pre-commit` hook run from Lagrange's top level adds a median 1.78 s with one staged `.ex` file and 0.02 s with none (3 runs each). Table: `openspec/changes/remove-the-places-agents-get-stuck/design.md`, Risks.

## From the change brief (`testing/FR-1036`)

MEASURED 2026-11-05 in the lane worktree of `hand-back-a-lane-after-a-trial-merge`: the bytes `mix gatehouse.brief --change <id>` prints, against the proposal's target of under 40 KB read before the first edit (75 to 100 KB before).

| Change | Contexts named | Bytes |
| --- | --- | --- |
| `hand-back-a-lane-after-a-trial-merge` | `Gatehouse`, `Handback` | 4511 |
| `grade-what-an-agent-changed` | `Gatehouse`, `Readonly`, `SourceRules` | 7954 |
| `catch-on-commit-what-the-push-catches` | none under the declared tree | 478 |

Lagrange's `.gatehouse.exs` declares no `brief:` section, so `mix gatehouse.brief --change` there stops naming the missing section. The figures come from `Gatehouse.Brief.Change.text/2` with a throwaway declaration: one `:l2` context per top-level module of `packages/gatehouse/lib/gatehouse`, the namespace `Gatehouse` as `:l3`. The precommit step list is most of each context's bytes.

MEASURED 2026-11-06 with the `brief:` section of `patches/gatehouse-brief.patch` in that change, over `ops/contexts.exs`: `act-for-members-on-every-durable-job` (`Engine`, `Outbox`) prints 14266 bytes and `close-the-tenant-gaps-of-durable-listeners` (`Engine`, `Outbox`, `Product`) 17058; a change that names only `packages/gatehouse*` paths prints about 810 bytes, since those packages sit outside the `Lagrange` namespace.

## From the coding loop design (`run-a-change-through-a-coding-loop`)

### Fresh-session ramp-up ("why batch tasks")

MEASURED 2026-11-06 over the 40 lane transcripts of 2026-11-05 that made an edit, counted up to each session's first edit tool call: a median of 11.0 minutes (quartiles 6.7-14.0), 98K tokens of context growth past the shared 52K prefix (quartiles 75K-115K), and 10.6 KB of rules read through tool calls (quartiles 6.7-17.9 KB). The first tool call comes after a median of 3 seconds. Full record: `2026.md`.

### The agent CLI's real turns (task 2.7)

MEASURED 2026-11-06, Claude Code 2.1.280: `record.sh` 33 s, the CLI tier tests 27 s (20 s in `coding-loop/FR-007/S1`). Record: `2026.md`.

## From the load flakes (`name-the-load-flakes-and-fix-them-at-their-causes`)

Each row is a `mix gatehouse.flake` run (`testing/FR-1047`) on a machine with 14 schedulers that other lanes shared, so the 1-minute load average is given as read before and after the run.

- MEASURED 2026-11-06, `packages/gatehouse/test/gatehouse/tests/durations_test.exs --repeat 20 --load 2`, load 30 to 99: 20 of 20 before the fix. After it (`GenServer.stop/1` in place of `:sys.get_state/1`, SCR-001), load 52 to 121: 20 of 20.
- MEASURED 2026-11-06, `gatehouse_openspec` whole suite (task 3.6), load 52 to 72: alone 109 s; two copies side by side with the `:tmp_dir` fix 125 s, 1.15 times alone.
- MEASURED 2026-11-06, `gatehouse_openspec` whole suite, two side-by-side copies of `--repeat 20 --load 1`, load 90 to 272: stopped after one run each. Both failed, neither on a `:tmp_dir` path (SCR-002: `BackgroundGateTest` FR-1033/S1 "the commit took 6374 ms", `RenumberTest` a 60 s timeout).
- MEASURED 2026-11-06, `packages/gatehouse/test/gatehouse/heavy_run_test.exs:299` (`testing/FR-935/S5`, task 3.1) `--repeat 20 --load 2`, load 119 to 213: 19 of 20 before the fix; run 4 (seed 642454) failed "no matching message after 30000ms" in `assert_in/2`.
- MEASURED 2026-11-06, `packages/gatehouse/test/mix/tasks/gatehouse_run_test.exs` (task 3.2) `--repeat 20 --load 2`, load 190 to 272: 20 of 20 on the base. H5 is not reproduced; the file's two gate runs already use one-step fixtures.
- MEASURED 2026-11-06, `packages/lagrange_kernel/test/lagrange/outbox/durable_signal_test.exs` (task 2.1) `--repeat 20 --load 2`, load 118 to 272: 9 of 9 before the run was stopped to free the shared machine. The listener's `send/2` runs inside `perform_job/2` in the test process, so H1's out-of-process delivery does not occur in this file.
- MEASURED 2026-11-06, `packages/lagrange_engine/test/lagrange/engine/flow/transition_signals_test.exs:73` (task 2.2) `--repeat 20 --load 2`, load 118 to 272: 2 of 2 before the run was stopped to free the shared machine.
- MEASURED 2026-11-06, `packages/gatehouse/test/gatehouse/heavy_run_test.exs:319` (`testing/FR-935/S5`, task 3.1) `--repeat 20 --load 0.5` (7 load processes), load 121 to 59, 229 s: 20 of 20 after the fix, where `beam/3` waits for the child's own `booted` line before the test's clock starts. No `gatehouse-flake-load` process was left after the run.
- MEASURED 2026-11-06, `gatehouse_openspec` whole suite (task 3.6), two side-by-side copies of `--repeat 20 --load 0`, load 72 to 36: 18 of 20 and 17 of 20, with no `File.Error` and no failure on a `:tmp_dir` path. All five failures were the archive index property stopped by ExUnit's 60 s timeout inside file calls (H13, SCR-005); alone it takes 0.3 s. Wall 2735 s and 2705 s for 20 runs, 137 s a run against 109 s alone, 1.25 times. No `gatehouse-flake-load` process was left.
- MEASURED 2026-11-06, `gatehouse_openspec` whole suite (task 3.6), two side-by-side copies of `--repeat 20 --load 0` after the H13 fix, load 28 to 25: 20 of 20 each, wall 1443 s and 1424 s, 72 s a run against 71 s for one run alone at load 23 to 25. No `gatehouse-flake-load` process was left.
- MEASURED 2026-11-06, `packages/gatehouse/test/gatehouse/reported_overflow_test.exs` (task 3.3) `--repeat 20 --load 0.5`, load 21 to 25, 34 s: 20 of 20 on the base. H6 is not reproduced.
- MEASURED 2026-11-06, `packages/gatehouse/test/gatehouse/graph_seed_ranks_test.exs` (task 3.4) `--repeat 20 --load 0.5`, load 25 to 28, 26 s: 20 of 20 on the base. H7 is not reproduced.
- MEASURED 2026-11-06, `packages/gatehouse/test/mix/tasks/lagrange_maintain_test.exs`, which holds the `--json` case task 3.5 places in `maintain_test.exs`, `--repeat 20 --load 0.5`, load 28 to 36, 49 s: 20 of 20 on the base. H8 is not reproduced.
- MEASURED 2026-11-06, task 4.1 at `--repeat 20 --load 0.5`: `packages/gatehouse_openspec/test/gatehouse/open_spec/archive_index_test.exs` 20 of 20, load 36 to 36, 45 s; `packages/gatehouse_openspec/test/gatehouse/open_spec/obligation_lock_test.exs` 20 of 20, load 36 to 37, 42 s; `packages/lagrange_engine/test/lagrange/engine/compaction_pass_log_test.exs` 20 of 20, load 37 to 60, 520 s. No `gatehouse-flake-load` process was left after any run.
- MEASURED 2026-11-06, `packages/lagrange_kernel/test/lagrange/outbox/durable_signal_test.exs` (task 2.1) `--repeat 20 --load 0.5`, load 53 to 57, 462 s: 20 of 20 on the base. H1 is not reproduced.
- MEASURED 2026-11-06, `packages/lagrange_engine/test/lagrange/engine/flow/transition_signals_test.exs:73` (task 2.2) `--repeat 20 --load 0.5`, load 57 to 28, 228 s: 20 of 20 on the base. H3 is not reproduced.
- MEASURED 2026-11-06, `packages/lagrange_engine/test/lagrange/engine/directive_exactly_once_test.exs` (task 2.3) `--repeat 20 --load 0.5`, load 28 to 32, 232 s: 20 of 20 on the base. H4 is not reproduced. No `gatehouse-flake-load` process was left after any of these three runs.
