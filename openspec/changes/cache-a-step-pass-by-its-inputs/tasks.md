## 1. The key and the store

- [x] 1.1 Write `testing/FR-1186/S1` to `S3` first in `packages/gatehouse/test/gatehouse/step_key_test.exs`, over two temporary worktrees of one fixture repository, a temporary pass store and a step whose run writes a marker file. They are red on `main`, where the second worktree writes a marker. Then add the key of design D1 and the lookup of D3 to `Gatehouse.Gates.run_with_ledger/3`. Verify S1 to S3. Oracle: dropping the `inputs` string or the check build from the key fails S3; matching tracked files only fails S1 when the docs are untracked.
  Fault-injection: packages/gatehouse/lib/gatehouse/step_key.ex -- dropped the inputs string from the key parts in key/4
  Caught-by: packages/gatehouse/test/gatehouse/step_key_test.exs -- "a changed inputs string or a rebuilt check reruns the step"
  Fault-injection: packages/gatehouse/lib/gatehouse/step_key.ex -- dropped build/1 from the key parts in key/4
  Caught-by: packages/gatehouse/test/gatehouse/step_key_test.exs -- "a changed inputs string or a rebuilt check reruns the step"
  Fault-injection: packages/gatehouse/lib/gatehouse/step_key.ex -- listed tracked files only (`ls-files --cached`) in files/1
  Caught-by: packages/gatehouse/test/gatehouse/step_key_test.exs -- "a changed or new matched file reruns the step"
- [x] 1.2 Write `testing/FR-1186/S4` first, then record a key only for `:ok` and `:warned`, and make `--all` bypass the lookup. Verify S4 and `verification/FR-069/S1` to `S4`. Oracle: recording on `:failed` or reading keys under `--all` fails S4.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- record_key/3 also recorded `:failed` results
  Caught-by: packages/gatehouse/test/gatehouse/step_key_test.exs -- "a failure and a full run record nothing"
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- run_with_ledger/3 read keys under `all: true` (keys for live in on_key)
  Caught-by: packages/gatehouse/test/gatehouse/step_key_test.exs -- "a failure and a full run record nothing"
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- run_with_ledger/3 recorded keys under `all: true` (keys for live in record_key)
  Caught-by: packages/gatehouse/test/gatehouse/step_key_test.exs -- "a failure and a full run record nothing"
  Fault-injection: packages/gatehouse/lib/gatehouse/step_key.ex -- keys/3 left `.gatehouse.exs` and the `tests:` globals out of the matched files
  Caught-by: packages/gatehouse/test/gatehouse/gates_since_test.exs -- "a changed test global or .gatehouse.exs runs every step whole"
- [x] 1.3 (found by task 3.1, design D1 decision of 2026-11-17) Write a second `testing/FR-1186/S1` test first in `packages/gatehouse/test/gatehouse/step_key_test.exs`, a check that holds `__DIR__` compiled from the same source in each of two worktrees; red while the build is each module's md5. Then key a module by the content of its source file, with the Elixir and OTP versions, and by its md5 when it has no readable source. Verify S1 to S4 and `testing/FR-1187/S1`. Oracle: the md5 build fails the new test's reuse; a build blind to the source's content fails its rerun after an edit.
  Fault-injection: packages/gatehouse/lib/gatehouse/step_key.ex -- code/1 returned the module's md5 only
  Caught-by: packages/gatehouse/test/gatehouse/step_key_test.exs -- "a check compiled in each worktree from the same source keeps its key"
  Fault-injection: packages/gatehouse/lib/gatehouse/step_key.ex -- source/1 hashed the source file's path, not its content
  Caught-by: packages/gatehouse/test/gatehouse/step_key_test.exs -- "a check compiled in each worktree from the same source keeps its key"
  Fault-injection: packages/gatehouse/lib/gatehouse/step_key.ex -- source/1 hashed a constant in place of the content
  Caught-by: packages/gatehouse/test/gatehouse/step_key_test.exs -- "a check compiled in each worktree from the same source keeps its key" (the rerun after the edit, line 123)

## 2. Key misses

- [x] 2.1 Write `testing/FR-1187/S1` first, then drop the key and mark the failed ledger row `key miss` when a `--all` run fails a keyed step (design D4). Verify S1. Oracle: a miss that leaves the key in place, or leaves the ledger row unmarked, fails S1.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- key_miss/3 left the key in place (no StepKey.drop/2)
  Caught-by: packages/gatehouse/test/gatehouse/step_key_test.exs -- "a full run that fails a keyed step drops the key and marks the ledger row"
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- key_miss/3 returned the result with its message unmarked
  Caught-by: packages/gatehouse/test/gatehouse/step_key_test.exs -- "a full run that fails a keyed step drops the key and marks the ledger row"

## 3. Measure

- [ ] 3.1 Run `mix gatehouse.run prepush` on two land trees made from the same `main` commit, the second after a merge that changes no file a keyed step's `paths:` match, and record under this task each keyed step's hash time, its median run time and the second tree's wall time against the first, with `MEASURED <date>` and a row in `docs/agents/measurements.md`. Remove the key from any step whose hash takes more than half its median run. {no-behavior: measurement; the tests of 1.1 cover the logic}
  Record (MEASURED 2026-11-17, developer Mac, load 28 to 45 on 14 CPUs; the Mac's toolchain is off its pins, so the 18 keyed steps ran through `Gatehouse.Gates.run_with_ledger/3` with the prepush planner, not through `mix gatehouse.run prepush`): tree A at `0d39110c0`, tree B the same commit plus a no-ff merge that adds one README line. A ran all 18 in 208.4 s wall; B skipped all 18 on their key in 1.9 s wall. The run of each step in A, then its hash alone (warm, median of 5; each figure includes the shared 159 ms `git ls-files`), in seconds: source_rules 40.8 / 0.66, replay_keys 3.4 / 0.25, loop.rehearsal 9.7 / 0.27, ansible_lint 93.5 / 0.22, role_render 11.7 / 0.31, tree_guards 15.7 / 0.44, package_surface 34.9 / 0.44, complexity 1.9 / 0.52, deprecations 9.8 / 0.30, registries 48.4 / 0.51, rule_tests 8.9 / 0.27, signal_listeners 9.0 / 0.36, pubsub_check 16.9 / 0.27, described_actions 19.9 / 0.31, gettext 52.9 / 0.40, migrations.check 6.9 / 0.16, check_comments 2.1 / 0.20, image_packages 7.2 / 0.18. All 18 keyed together: 0.89 s. The first measurement, under the compiled-md5 build, hit 0 of 18 in B (317.4 s against 108.8 s in A), which task 1.3 fixed. Against the median of the prepush ledger rows (`scr/003-weigh-the-hash-against-the-mean-run.md`), the hashes of tree_guards, complexity, deprecations, rule_tests and signal_listeners exceed half the median and stay under half the mean; this task stays open until SCR-003 is decided.

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate cache-a-step-pass-by-its-inputs --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
