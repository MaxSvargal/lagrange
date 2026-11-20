## 1. Baseline

- [x] 1.1 Record the oracle before any edit: on the tree this change starts from, run `mix gatehouse.step source_rules --format json`, and the same for `registries`, `dead_paths`, `package_surface` and `text`, each with `--all` scope, and keep the five JSON outputs. Count `git` processes with a counting `git` wrapper first on the PATH. Expected on that tree, from the design's table: 146, 309, 45 and 153 processes.
  {no-behavior: measurement only}
  - Recorded 2026-11-19 on land/1118f at 6e7cb7d26 (base `main`), one run each, 1-minute load 9.3 to 12.8 on 14 cores. The JSON of each step is `{"status":"passed",...,"findings":[]}`: a step with no `check` reports on stderr, so the oracle is the JSON plus the step's stderr without compile and timing lines (source_rules 32 lines, registries 5, package_surface 766). `git` processes, the 24 Mix starts for path deps included: source_rules 1,472, registries 460, dead_paths 104, package_surface 455, text 28. The tree has outgrown the design's counts: source_rules spends 1,306 of its processes in `Gatehouse.Base.fork/2` (6 each) and `git log` (1 each), once per changed test file in `test_integrity`'s `Base.person_commit/3`, 184 files against `main`; the other 142 list and diff. The outputs are kept beside the lane run, outside the repository.

## 2. One listing per run

- [x] 2.1 Write `testing/FR-1055/S1` and `S2` first in `packages/gatehouse/test/gatehouse/run_listing_test.exs` over a fixture repository and a counting `git` wrapper; S1 is red on `main` with one `ls-files` per base directory. Then list once per run by design D1 and D2. Verify S1, S2 and the existing `source_rules`, `registries` and `dead_paths` tests. Oracle: the five JSON outputs of task 1.1 equal the outputs after the change, byte for byte; a listing that drops untracked files passes the count and fails this equality.
  - S1 and S2 were red on 6e7cb7d26 and are green now, with 27 test files of `source_rules`, `registries`, `dead_paths`, `package_surface`, `text`, `test_integrity`, `Base` and `SourceCache` (174 tests). One `git ls-files` with tags, stage and others lists the run's repository, shared through `SourceCache.once/2` only inside a memoized run; a directory under a nested repository, or one the listing ignores, lists itself. A tree outside any repository is walked on disk. `Base.fork/2` and the diffs of `new_exports` and `test_hygiene` run once per run too. Oracle on the same tree: the JSON and stderr of `source_rules`, `registries`, `dead_paths` and `text` are byte-equal to task 1.1; `package_surface` is equal once its unordered lists are sorted, because two runs after the change differ from each other in that order alone.
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules.ex -- `git_files/2` left the untracked and modified paths out of `files`
  Caught-by: packages/gatehouse/test/gatehouse/run_listing_test.exs -- "testing/FR-1055/S1", "testing/FR-1055/S2"; packages/gatehouse/test/gatehouse/source_rules_test.exs -- "the walk listed/2 in a checkout keeps what is a regular file on disk, tracked or new, and not ignored"
- [x] 2.2 Measure the five steps again as in task 1.1 and record the counts and wall times in the design's table with `MEASURED <date>` and the load. Target: at most 3 `git` processes per step, and `source_rules` whole-tree wall at or under 10 s at a 1-minute load under 10.
  {no-behavior: measurement only}
  - Recorded 2026-11-19 in the design's Measurements and in `docs/agents/measurements.md`. The listing is 2 `git` processes per step; the other processes are `test_integrity`'s per-file `git log` and `package_surface`'s base history, not listing. `source_rules` ran 61.61 s at load 9.61: target missed, on CPU in the rules; the design's open question names the profile that follows.

## 3. Text prefilter

- [x] 3.1 Write `testing/FR-1056/S1` first in `packages/gatehouse/test/gatehouse/text_test.exs`, counting line matches through a test seam; red on `main`, where every text file is split. Then add the lead-byte prefilter by design D3. Verify S1 and the existing `text` tests. Oracle: the `text` JSON output of task 1.1 is unchanged; a prefilter on `0xD0` and `0xD1` alone passes S1 and misses U+0500 to U+052F, so S1's fixture holds U+0501.
  - The seam is a call trace of `Gatehouse.Text.cyrillic?/1`, so the module gains no test hook. S1 was red on 6e7cb7d26 (the ASCII, accented and `.gatehouse.exs` lines were matched too) and is green with the 5 other `text` tests. The lead bytes are derived from the checked ranges at compile time and equal D3's list. Oracle: the `text` step's JSON and stderr on the lane tree, which adds no byte `0xD0` to `0xD4`, are byte-equal to task 1.1.
  Fault-injection: packages/gatehouse/lib/gatehouse/text.ex -- the prefilter matched only `0xD0` and `0xD1`
  Caught-by: packages/gatehouse/test/gatehouse/text_test.exs -- "testing/FR-1056/S1"
- [x] 3.2 Measure the `text` step as in task 1.1. Target: VM CPU at or under 0.3 s, from 1.08 s.
  {no-behavior: measurement only}
  - Recorded 2026-11-19 in the design's Measurements and in `docs/agents/measurements.md`: VM CPU per `Text.findings/1` call fell from 1,701 to 1,819 ms to 373 to 493 ms at a 1-minute load of 16 to 18. Target missed by about 0.08 s at that load; the rest is reading the 10,832 listed files.

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate scan-the-repository-once-per-gate-run --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
