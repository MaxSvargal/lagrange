## 1. The rule

- [x] 1.1 Write `verification/FR-903/S2` to `S4` first in `ops/test/gates/no_root_walk_test.exs` beside the existing S1, each on a fixture source file under the rule's globs; red on the base, whose regex sees neither the mid-pattern `**`, the piped data pattern, nor the recursion. Then replace the `no_root_walk` matcher in `ops/lib/gates/source_rules/core.ex` with design D1's `ast/1` predicate and make its message name `Gatehouse.SourceRules.listed/3` and the seam. Verify S1 to S4 and the ops suite's other source-rule tests. Oracle: a predicate that reads only the first argument misses the piped `Path.wildcard()` of S2; one that flags every `File.ls!` names the flat listing of S3. {tokens: 15000}
  - Fault-injection: the pipe clause removed from `walk_node?/1`.
  - Caught-by: `ops/test/gates/no_root_walk_test.exs` S1 and S2.
- [x] 1.2 Write `verification/FR-903/S5` first in the same file over a fixture checkout with a base commit holding `ops/baselines/root_walks.tsv`; red on the base, which reads no baseline. Then add design D2's count check to the rule: per-file counts against the rows, stale rows, and new rows against `Gatehouse.Bookkeeping.AtBase.tree/1`. Verify S1 to S5. Oracle: a check that compares only the sum passes the fourth variant; one that skips the base read passes it too. {tokens: 12000}
  - Fault-injection: the base read of the baseline skipped.
  - Caught-by: `ops/test/gates/no_root_walk_test.exs` S5.

## 2. Today's walks

- [x] 2.1 Run the widened rule over the tree with `mix gatehouse.step source_rules --all` and sort its findings by design D2: walks of a build or dependency directory, of one fixed named directory, or under a non-git root get a `no_root_walk` row in `ops/seams.exs` with its reason; list the rest for 2.2. Verify each new seam row names a file the rule finds and a reason of D2's three. {no-behavior: seam data for the rule of 1.1; graded by S1 to S5} {tokens: 8000}
- [x] 2.2 Write `ops/baselines/root_walks.tsv` from 2.1's remaining findings, one sorted `<path>\t<count>` row per file, in the same commit as 1.1 to 2.1 so the gate lands green. Time the rule cold and warm with `mix gatehouse.step source_rules --all` against design's Load and time budget and record both as `MEASURED <date>` in design.md and `docs/measurements/2026.md`, with the baseline's sum as the Metric's start. Verify `mix precommit` is green and the sum equals the findings of 2.1 not seamed. {no-behavior: baseline data and a measurement} {tokens: 8000}

## 3. The hot steps

- [x] 3.1 Write `verification/FR-1307/S1` and `S2` in `packages/gatehouse/test/gatehouse/ignored_tree_walks_test.exs` by design D3, `async: false`, with a `process_internals` row in `ops/seams.exs`. The tests guard code that already lists through git; if either is red on the base, fix the step's walk through `listed/3` in this task and lower its baseline row. Verify S1, S2 and that the fixture's tracked findings match the run without the ignored directories. Oracle: restoring a root-wide `Path.wildcard` in `Gatehouse.SourceRules.files/2` lists `_build/` and fails S1. {tokens: 15000}
  - Fault-injection: a root-wide `Path.wildcard` restored in `walk/2` of `Gatehouse.SourceRules`.
  - Caught-by: `ignored_tree_walks_test.exs` S1.
- [x] 3.2 Write `verification/FR-1307/S3` in `packages/gatehouse_openspec/test/gatehouse/open_spec/spec_refs_ignored_tree_test.exs` the same way, with its `process_internals` row; this branch's base already holds `gates/FR-029`'s listing. Verify S3 and the spec refs suite. Oracle: restoring `223de52c0`'s `Path.wildcard/1` per glob ref in `Gatehouse.OpenSpec.SpecRefs` lists the nested worktree and fails S3. {tokens: 10000}
  - Fault-injection: `Path.wildcard` restored per glob ref in `Gatehouse.OpenSpec.SpecRefs`.
  - Caught-by: `spec_refs_ignored_tree_test.exs` S3.
- [x] 3.3 Write `verification/FR-1308/S1` first in `packages/gatehouse/test/gatehouse/source_cache_object_id_test.exs` by design D3, tracing `read_file` requests, `async: false`, with its `process_internals` row; red on the base, whose `fetch/4` reads every file. Then make `list_files/1` in `Gatehouse.SourceRules` keep the object ids of unmodified regular entries under `{:objects, root}` and make `Gatehouse.SourceCache.fetch/4` key on them before reading, by design D5. Verify S1, `source_cache_test.exs`, `scenario_links_test.exs` and `mix precommit`. Oracle: a key that uses the object id for a file `--modified` names returns the cached result for the edited file and fails S1's equal-results assertion; a `fetch/4` that reads before the lookup reads all 50 files and fails S1. {tokens: 15000}
  - Fault-injection: the read moved before the object-id lookup, and separately the object id used for a modified file.
  - Caught-by: `source_cache_object_id_test.exs` S1.
- [x] 3.4 Time `mix openspec.check --all` on a warm cache and an unchanged tree at a one-minute load of 50 or more, three runs, and record each run's load, total and `scenario links` time as `MEASURED <date>` in design.md and `docs/agents/measurements.md`, beside the 11.6 s row of `check-the-openspec-tree-in-thirty-seconds`. Verify `scenario links` is under the proposal's 3 s target, or write the miss and its cause in design.md, Options, against its Switch if. {no-behavior: a measurement; the logic is graded by 3.3} {tokens: 8000}
  - Result: MEASURED 2026-11-17, `scenario links` 10.7 / 5.9 / 7.4 s at load 25 to 38, a miss against 3 s, written in design.md.

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate walk-no-disk-for-what-git-lists --strict`, and count the lines added with `git diff --stat` against the base, within the proposal's budget of 400. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 8000}
  - Result: precommit green, ids no collision, openspec check clean, validate --strict valid; 582 lines added across both changes (see hand-back).
