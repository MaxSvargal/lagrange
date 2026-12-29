## Why

The overload rerun of `testing/FR-1349` reruns a failed `affected` step as a
whole: `mix gatehouse.step affected --all` on the least loaded seat
(`packages/gatehouse/lib/gatehouse/gates/overload.ex:277`), which selects
every test file again and runs the steps it needs first. It does so even
when the first run already proved a real red by a test that failed alone
(`testing/FR-1006`), which no seat or load can turn green. On dev1 the
suites step reruns this way in most red prepush runs, and the rerun
costs as much as the first run.

- MEASURED 2026-11-20 on loop host dev1 (read only, the 60 newest
  `~/loops/logs/prepush-*.log`, 2026-11-16 to 11-20, about 30 of them
  Lagrange suite runs): 18 runs printed "affected: failed at load X over
  ceiling 24; rerunning it once", at loads 26 to 138. The reruns took about
  8000 s of wall in all (for example `22c3a8db` 2103 s, then 1387 s;
  `b335cd8f` 1378 s, then 1471 s; `b3ea9d09` 882 s, then 1094 s). 14 of the
  18 failed again.
- In most of those 14 the first run already held a test reported "fails
  alone": `3c278fa4` `config_keys_cover_reads_test.exs:31`, `f826eb4a`
  `package_tmp_dir_run_test.exs:16`, `f5bd96f0`, `da3592af` and
  `b3ea9d09` `serial_targets_test.exs:37` and `:51`, `38c7aaae`
  `async_modules_test.exs:26`, `4874d2b3` `runtime_config_test.exs`,
  `e9f15dd8` `loop_serve_edge_test.exs:180`.
- The 2 reruns that went green (`42aed60e`, item `ops-r2+1`; `3ee1828e`,
  item `gatehouse_openspec-r1`) were items that ended on an ExUnit timeout,
  with no test that failed alone. Each reran every selected file: 1725 s
  and 2292 s, where the one failed item would have done.

Evidence and the per-run table: design.md, Evidence.

## What Changes

- **A proven red is not rerun (`testing/FR-1422`).** When the suites step
  failed over the ceiling and any of its failed tests failed alone, the
  step is failed at once: no rerun, no wait for a seat. Its report names
  the tests that failed alone and that the step was not rerun because of
  them.
- **Otherwise the rerun runs only what did not pass.** The rerun of an
  overload red of the suites step runs the test files the first run did
  not pass (the files of its failed items, and of the items it did not
  start), not a fresh selection of the whole tree. The rerun still runs once,
  on the seat `testing/FR-1349` picks, and a green rerun is still
  `ENVIRONMENT (overload)`.
- **The suites step says which tests failed alone.** Its result carries
  the tests that failed alone and the files it did not pass, so the
  overload rerun reads them, not the step's text.

## Non-Goals

- Which steps rerun at all. `testing/FR-1378`
  (`rerun-only-load-sensitive-steps-on-overload`) decides that a load-steady
  step is not rerun. This change narrows the rerun of the suites step,
  which stays load-sensitive.
- The shared wait of `testing/FR-1379` and the seat pick of
  `testing/FR-1349`, which are reused as they are.
- How a failed test is rerun alone (`testing/FR-1006`, three reruns) and
  the stop rule of `testing/FR-1073`.
- Load-sensitive steps other than the suites step (`loop.rehearsal`,
  `tree_guards`, `package_tests`): they have no tests that fail alone to
  read.

## Capabilities

### New Capabilities

### Modified Capabilities

- `testing`: adds `testing/FR-1422`. `testing/FR-1349` lives in the
  approved change `route-heavy-runs-to-the-seat-that-finishes-first` and
  `testing/FR-1378` in `rerun-only-load-sensitive-steps-on-overload`, not
  yet in `openspec/specs`, so the requirement is ADDED and this change
  depends on the latter.

## Metric

Wall time of the overload reruns of `affected` in the dev1 prepush logs.
EXPECTED: of the about 8000 s measured over 18 reruns, the reruns of the
red runs that already held a "fails alone" test go to 0 s. A rerun after a
timed-out item runs that item's files only, so it takes minutes, not the
1725 s and 2292 s of the two green flips. That is about 270 s per Lagrange
suite run on average and about 450 s per red one. Falsified if, over the
first 30 Lagrange suite runs on dev1 after task 2.1 lands, the overload
reruns of `affected` still take more than half of the 8000 s baseline per
30 runs, counted the same way (task 3.1).

## Impact

- `packages/gatehouse`, app `gatehouse`: `Gatehouse.Gates.Overload` reads
  the suites step's result before it reruns and passes the files to the
  rerun; `Gatehouse.Tests.Lanes` puts the tests that failed alone and the
  files it did not pass into its result's `stats`; `mix gatehouse.step`
  takes `--files` for the suites step; the remote seat's `step:` request
  carries the files.
- `docs/agents/gates.md`: one line on the overload rerun of `affected`.
- No Ash resource, no stored data, no host change.
