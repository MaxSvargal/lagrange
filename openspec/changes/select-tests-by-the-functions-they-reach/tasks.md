## 1. The node graph (`testing/FR-1296`)

- [x] 1.1 Write `testing/FR-1296/S1` to `S11` first over fixture repositories in `packages/gatehouse/test/gatehouse/tests/reach_test.exs`, then add `Gatehouse.Tests.Reach` (`parse/2`, `graph/1`, `reach/2`) as design.md Decisions 1 to 4 describe. Done when `reach_test.exs` grades S1 to S11 green and `closure_test.exs` still passes. Oracle: a reach over module-level edges passes S2, S4, S5 and S6 and fails S1 and S3; a parser that keeps `@behaviour` as a user attribute fails S7; a literal followed as code fails S9; a literal that never reaches code fails S10.
  Verify: `cd packages/gatehouse && mix test test/gatehouse/tests/reach_test.exs test/gatehouse/tests/closure_test.exs test/gatehouse/tests/affected_test.exs` (35 passed)
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach.ex -- a remote call reached all of the module and all of a module was every node (module-level reach)
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_test.exs:63 -- "a function of a reached module that the test cannot run" (and :97, "an attribute a reached function reads")
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach.ex -- `@behaviour` and the other reserved attributes parsed as user attributes
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_test.exs:172 -- "a behaviour declared in a nested module"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach.ex -- every literal followed as code, whatever the naming code and the file's extension
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_test.exs:213 -- "a file read as data is a leaf"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach.ex -- a literal in code that evaluates files reached the file as a leaf only
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_test.exs:236 -- "a file the code evaluates"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach.ex -- a file that fails to parse scanned as empty, as the module closure does
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_test.exs:333 -- "a file the parser cannot read"
- [x] 1.2 Give a module defined in two files its nodes per file, add `mix gatehouse.reach --compare`, which prints each test-and-file pair in a node closure and not in the module closure, and write `testing/FR-1296/S12` first, then add `mix gatehouse.reach --stats`. Done when `reach_test.exs` grades a two-file fixture and S12 green and `mix gatehouse.reach --compare` on this tree prints no pair over the files the module graph scans (the prototype printed 7, all from duplicate modules), and names each file outside them that the other pairs pass through, with their count. Oracle: merging the two files' nodes fails the fixture; an own reach that keeps the helper's reach fails S12.
  Note: SCR-001 (accepted) makes an evaluated data file a leaf; SCR-002 (accepted) counts apart the pairs through files the module graph does not scan. On tree `560525f3` `--compare` prints 0 pairs and 16463 through 41 such files, each named with its count (`ops/tiers.exs` and the test kit's `tiers.exs` 1037 tests each, `lagrange_hosting/test/shares.exs` 131, the packages' `mix.exs` 118 to 121, `config/config.exs` 91).
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/reach_test.exs test/gatehouse/tests/closure_test.exs test/gatehouse/tests/affected_test.exs` (40 passed), then `mix gatehouse.reach --compare` at the root ("0 pair(s)")
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach.ex -- a local call reached the name in every file that defines the module
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_test.exs:354 -- "a module defined in two files keeps its nodes per file"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach_report.ex -- the own reach was the full closure
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_test.exs:382 -- "the own reach leaves out the helper and the globals"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach.ex -- every evaluated file followed as code (no data leaf, SCR-001)
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_test.exs:281 -- "an evaluated file that defines no module and makes no call is data"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/closure.ex -- the app's `mix.exs` started the node reach as code
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_test.exs:312 -- "the app's mix.exs is a leaf of the closure"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach_report.ex -- the comparison kept the edges out of files the module graph does not scan
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_test.exs:257 -- "the comparison counts apart the pairs through a file evaluated as code"
- [x] 1.3 Compute every closure per strongly connected component with bit sets over files, memoized. Done when a run in a fresh process after an edit of one file, with the parse cache and the compiler's records in place, started at a load average of at most 40 on the developer Mac, takes at most 40 s for the graph, every closure and every key, the compile of the changed packages apart, recorded in design.md Decision 7 as `MEASURED <date>` with the host and load. {after: build-one-dependency-graph-from-the-compiler#2.3} {tier: standard}
  {no-behavior: a performance measurement; the result is graded by 1.1}
  Note: deferred on 2026-11-16 by the orchestrator: the measurement needs a faster node build and a quiet host (load average 13 to 27 on the developer Mac that day); `Reach.files_from/2` already closes each component once with a bit set, and the timing waits.
  Note: 2026-11-17, partial: each node's key entry is built once for all tests (node keys 41.3 s to 12.8 to 18.6 s), and each key task gets the graph without its parsed sources (7.6 to 9.0 s), the keys unchanged; the 1.5 times bound measured 0.85 to 1.77 at load average 40 to 52 (design.md Decision 7), so the task stays open for a quiet host.
  Note: 2026-12-29, partial: the key pass numbers the nodes once in entry order (node keys 28.8 to 29.4 s before, 10.2 to 11.1 s after, the keys unchanged); `node_key_test.exs` now grades the path filter of a key. The build and every closure take 3.32 to 4.10 times the module build on a quiet host, so the 1.5 times bound is missed and the task stays open.
  Note: 2026-12-30, the owner replaced the 1.5 times bound, which was never met on a quiet host, by a limit in seconds. The three edits started at a load average of at most 40 took 25.1, 34.2 and 36.2 s (design.md Decision 7).
- [x] 1.4 Write `testing/FR-1296/S13` first in `packages/gatehouse/test/gatehouse/tests/reach_test.exs` (SCR-004): an app whose `mix.exs` names a path dependency `only: [:dev, :test], runtime: false`, and a test that calls none of its functions. Done when `reach_test.exs` grades S13 green on the current code. Oracle: a reach that follows a `mix.exs` dependency as code fails S13.
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/reach_test.exs` (S13 green before any code change)
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/closure.ex -- each test file reached as code every scanned file under the path dependencies its app's `mix.exs` names
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_test.exs:200 -- "a dependency only for development and tests"
- [x] 1.5 Write `testing/FR-1296/S14` first in `packages/gatehouse/test/gatehouse/tests/reach_test.exs` (SCR-005), then read `tests: [inert_uses: [...]]` in `Gatehouse.Tests.Reach`, so a `use` of a named module does not make its module's body reach every node of the module, and name `Boundary` there in `.gatehouse.exs`. Done when `reach_test.exs` grades S14 and S6 green and task 5.1's selection is measured again. Oracle: a reach that ignores the list fails S14; one that drops the `use` edge to the named module fails S14's first clause; S6 (a `use` the list does not name) still passes.
  Note: a module-level `use` is recorded per module in the scan (`drivers`), and the graph decides whether it drives against the settings, so a changed list needs no new parse; the settings digest is in every key, so the list re-keys every test. Task 5.1's selection after it is 175 of 1612 and the own reach p50 251 (design.md Decision 8).
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/reach_test.exs test/gatehouse/tests/node_key_test.exs test/gatehouse/tests/closure_test.exs test/gatehouse/tests/affected_test.exs test/gatehouse/tests/closure_mode_test.exs test/gatehouse/tests/closure_triggers_test.exs test/gatehouse/tests/settings_test.exs` (65 passed)
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach.ex -- `driven_by?/2` ignored `inert_uses` and every module-level `use` drove its module
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_test.exs:174 -- "a use the settings name as inert"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach.ex -- a module-level `use` recorded no edge to the used module
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_test.exs:174 -- "a use the settings name as inert", its first clause (and :150, S6)

- [x] 1.6 Write `testing/FR-1296/S15` first in `packages/gatehouse/test/gatehouse/tests/reach_test.exs` (SCR-007), then add the edge in `Gatehouse.Tests.Reach`: a string literal equal to the name of a Mix task a module of the graph defines reaches all of that module. Done when `reach_test.exs` grades S15 green and the reach tests of task 1.5's Verify line still pass. Oracle: a reach with no string edge fails S15; one that maps the module to its name without `Macro.underscore` of each part fails S15 for a two-word part such as `lagrange_kernel`.
  Note: the scan records every string of dot-separated lowercase words as a task reference, and the graph resolves it against the `Mix.Tasks.*` modules it holds, so a renamed task needs no new parse of its callers; the reach scan version is now 6, so every cached reach scan is parsed again once. S15 runs one task through `Mix.Task.run/2` and one through a `mix` child, and a task no string names stays out.
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/reach_test.exs test/gatehouse/tests/node_key_test.exs test/gatehouse/tests/closure_test.exs test/gatehouse/tests/affected_test.exs test/gatehouse/tests/closure_mode_test.exs test/gatehouse/tests/closure_triggers_test.exs test/gatehouse/tests/settings_test.exs` (66 passed)
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach.ex -- `resolve/4` of a `{:task, name}` reference reached nothing
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_test.exs:201 -- "a Mix task run by its name"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach.ex -- `task_names/1` named each part with `String.downcase/1` in place of `Macro.underscore/1`
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_test.exs:219 -- "a Mix task run by its name", its `fx_kit.down` clause

- [x] 1.7 Keep a compared name and a settings file from reaching what they name (SCR-009): write the three tests first in `packages/gatehouse/test/gatehouse/tests/reach_test.exs`, then the rules in `Gatehouse.Tests.Reach`. A Mix task's name in a pattern is no edge, an evaluated file is code only when its calls can run something it names, and a named `mix.exs` is a leaf. Done when `reach_test.exs` grades them green, the other selection tests still pass, and design.md Decisions 7 and 8 hold the new figures. Oracle: a reach that keeps the old rule for any of the three fails its test; one that makes every evaluated file data fails the `project`, `handed`, `applied` and `bound` clauses.
  Note: the reach scan version is now 8, so every cached reach scan is parsed again once. `Ops.Ship` names its pathspec with `**`, which git reads the same and the reach does not follow.
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/reach_test.exs test/gatehouse/tests/node_key_test.exs test/gatehouse/tests/closure_test.exs test/gatehouse/tests/affected_test.exs test/gatehouse/tests/closure_mode_test.exs test/gatehouse/tests/closure_triggers_test.exs test/gatehouse/tests/settings_test.exs` (75 passed)
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach.ex -- a task's name in a pattern recorded as a task reference
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_test.exs:225 -- "a Mix task's name in a pattern runs nothing"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach.ex -- every call in an evaluated file made it code
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_test.exs:418 -- "an evaluated file whose calls run nothing it names is data"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach.ex -- no call made an evaluated file code
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_test.exs:418 -- "an evaluated file whose calls run nothing it names is data"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach.ex -- a named `mix.exs` followed as code
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_test.exs:499 -- "a mix.exs a test names is a leaf"

## 2. The key and the selection (`testing/FR-1297`, `testing/FR-001`, `testing/FR-002`, `testing/FR-003`)

- [x] 2.1 Write `testing/FR-1297/S1` to `S6` and `testing/FR-003/S6` first in `packages/gatehouse/test/gatehouse/tests/node_key_test.exs`, then add the node hash and the node key of Decision 6 behind `GATEHOUSE_CLOSURE=node`, with the module closure still the default. Done when `node_key_test.exs` grades them green and `closure_test.exs` passes in both modes. Oracle: a hash that keeps positions fails S1; a key over whole files fails S3 and `testing/FR-003/S6`; a hash that strips positions everywhere fails S6.
  Note: S1 to S6 grade the key here; their selection clauses (S1 selects nothing, S2's `--explain` line, S3 not selected, S4 and S5 selected) need the node selection and are graded with task 2.2.
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/node_key_test.exs test/gatehouse/tests/reach_test.exs test/gatehouse/tests/closure_test.exs test/gatehouse/tests/affected_test.exs` (49 passed), and the same with `GATEHOUSE_CLOSURE=node` plus `closure_triggers_test.exs` (52 passed)
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach.ex -- `node_hash/1` kept `:line` and `:column` in every node
  Caught-by: packages/gatehouse/test/gatehouse/tests/node_key_test.exs:72 -- "a comment or format change" (and :179, "a node that does not read its position keeps its key when it moves")
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/closure.ex -- the node key took each reached code node's file bytes in place of the node's hash
  Caught-by: packages/gatehouse/test/gatehouse/tests/node_key_test.exs:114 -- "an unreached function of the same file changes" (and :227, "a change to an unreached function keeps the pass")
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach.ex -- `node_hash/1` stripped the positions of a node that names `__ENV__`
  Caught-by: packages/gatehouse/test/gatehouse/tests/node_key_test.exs:164 -- "a node that reads its position"
- [x] 2.2 Write `testing/FR-1297/S7`, `testing/FR-001/S7` and the new wording of `testing/FR-002/S4` first, then select by changed nodes in `Closure.affected_in/3` (base hashes from `git show` of the changed `.ex` files, Decision 6) and print node causes in `mix gatehouse.affected --explain`. Done when `node_key_test.exs`, `closure_test.exs` and `affected_test.exs` grade them green. Oracle: a selection that ignores a file which lost a node fails `testing/FR-1297/S5`; one that reads only the working tree's hashes fails S2.
  Note: a change to a module's docs or types selects through its `{:docs, m}` node and `--explain` prints it as `<path>: @doc`, a form the requirement does not list.
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/node_key_test.exs test/gatehouse/tests/closure_test.exs test/gatehouse/tests/affected_test.exs test/gatehouse/tests/reach_test.exs test/gatehouse/tests/closure_triggers_test.exs` (55 passed), and the same with `GATEHOUSE_CLOSURE=node` (55 passed)
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/closure.ex -- `node_seeds/4` ignored the nodes a file lost since the base and seeded only its changed nodes
  Caught-by: packages/gatehouse/test/gatehouse/tests/node_key_test.exs:148 -- "a removed function"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/closure.ex -- `node_seeds/4` took the base hashes from the working tree's scan in place of `git show` of the base
  Caught-by: packages/gatehouse/test/gatehouse/tests/node_key_test.exs:98 -- "a reached function changes" (and :131, :148, :164)

## 3. The way back and the replay (`testing/FR-1298`)

- [x] 3.1 Write `testing/FR-1298/S3` and `S4` first in `packages/gatehouse/test/gatehouse/tests/closure_mode_test.exs`, then put the mode into the key and into the closure-miss line of `mix test.lanes --full`. Done when `closure_mode_test.exs` grades both green. Oracle: a key without the mode passes S3 and fails S4 after a mode switch reads a stale pass.
  Note: every node-mode key holds a mode entry; a module key holds none and keeps its value, so landing this re-keys no test under the default. A `closure: :tree` test is keyed over its files in both modes and is the case where the two keys could be equal.
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/closure_mode_test.exs test/gatehouse/tests/node_key_test.exs test/gatehouse/tests/closure_test.exs test/gatehouse/tests/affected_test.exs test/gatehouse/tests/reach_test.exs test/gatehouse/tests/closure_triggers_test.exs` (58 passed)
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/closure.ex -- the file key of a `closure: :tree` test held no mode entry under the node mode
  Caught-by: packages/gatehouse/test/gatehouse/tests/closure_mode_test.exs:112 -- "a pass recorded under one mode is not read under the other"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/affected.ex -- `miss_lines/1` named the mode `module` whatever the run file held
  Caught-by: packages/gatehouse/test/gatehouse/tests/closure_mode_test.exs:96 -- "a miss names its mode"
- [x] 3.2 Write `testing/FR-1298/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/reach_replay_test.exs`, then add `mix gatehouse.reach.replay --count N --seed S`. Done when `reach_replay_test.exs` grades both green and each leaves the fixture byte for byte as it was. Oracle: a replay that compares with the node selection's own run passes S1 and fails S2; a replay that restores only on success fails S2's last clause.
  Note: the replay runs `mix test` with no time limit per run, and a test file that also fails without a fault is left out of the misses; a fault that does not compile is reported as skipped, not as a miss.
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/reach_replay_test.exs` (2 passed)
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach_replay.ex -- each fault ran the node selection's own test files in place of the module-level closure's
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_replay_test.exs:116 -- "a replay that finds a miss"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach_replay.ex -- the fault's file was written back only when no test file failed
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_replay_test.exs:116 -- "a replay that finds a miss", its last clause (and :93)

- [x] 3.3 Write `testing/FR-1298/S5` first in `packages/gatehouse/test/gatehouse/tests/reach_replay_test.exs` (SCR-008), with the `:mix_test` stand-in failing the unselected test file on its first run only, then run each unselected failed test file again alone under the same fault in `Gatehouse.Tests.ReachReplay`, count it as a miss only when it fails again, and name it as not repeated otherwise. Done when `reach_replay_test.exs` grades S5, S1 and S2 green. Oracle: a replay with no second run fails S5; one that runs the second time without the fault fails S2.
  Note: each unselected failed test file runs alone, one `mix test` per file, after a fault's run; one whose second run does not finish is reported as timed out, and one whose second run does not compile counts as a miss. After a run that timed out, the unselected test files that failed when run together get the same second run. The stand-in passes a test file in its `once` list on every run after its first under the same fault.
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/reach_replay_test.exs test/gatehouse/tests/closure_mode_test.exs` (9 passed)
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach_replay.ex -- `again/4` counted each unselected failed test file as a miss with no second run
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_replay_test.exs:243 -- "a failure that does not repeat"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach_replay.ex -- `again/4` ran the second time with no fault on disk
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_replay_test.exs:116 -- "a replay that finds a miss"

- [x] 3.4 Run under each fault only the test files the node selection skips, and check a repeating failure alone without the fault (SCR-012). Done when `reach_replay_test.exs` grades both and `mix precommit` passes.
  Verify: `cd packages/gatehouse && mix test test/gatehouse/tests/reach_replay_test.exs`
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach_replay.ex -- the replay runs every test file the module-level closure selects
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_replay_test.exs:281 -- "only a test file the node selection skips runs"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach_replay.ex -- a repeating failure counts as a miss with no run without the fault
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_replay_test.exs:303 -- "a test file that fails without the fault too is no miss"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach_replay.ex -- a failed run that names no test file counts as passed
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_replay_test.exs:403 -- "a run that stops before its tests failed each of them"

## 4. Evidence on this tree

- [x] 4.1 With the orchestrator's go-ahead, run `mix gatehouse.reach.replay` within its 25 minutes (SCR-013). Record in design.md Decision 9 as `MEASURED <date>` the functions mutated, the tests each failed and selected, and the misses. Done when the run reports no miss. A miss stops the change: widen the rule that missed it, add its scenario, and run again. Needs a heavy run. {after: build-one-dependency-graph-from-the-compiler#2.3}
  {no-behavior: a measurement; no logic}
  Note: decided by the orchestrator on 2026-11-16 (standing permission 13), the replay first gets a time limit per `mix test` run like `mix gatehouse.mutate`'s (`Gatehouse.Mutation.Runner.mix_test/6`): `--baseline-timeout` (30 minutes) and `--timeout` (ten times the run without a fault, at least 30 seconds). A fault whose run times out runs again over its unselected test files only; when that times out too, the replay names them and exits non-zero. It prints one line per function: the test files run, selected and failed.
  Note: SCR-005 (accepted 2026-11-17): the replay runs after task 1.5, with `inert_uses: ["Boundary"]` in `.gatehouse.exs`, so a miss it finds counts against the list.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach_replay.ex -- a timed-out run counted as a pass, with no run of the unselected test files
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_replay_test.exs:423 -- "a fault that hangs an unselected test fails the replay"
  Note: run 2026-11-17 on the developer Mac (design.md Decision 9): 18 faults, 11 misses. 2 were a defect of the replay (the node selection of a global file skipped the globals rule, now fixed), 1 is a Mix task named by a string (SCR-007), 8 did not fail again under the same fault (load, SCR-008). Stays open until a run after SCR-007 and SCR-008 (tasks 1.6 and 3.3) reports no miss.
  Note: checked again 2026-12-29 on the developer Mac (design.md Decision 9): one miss in 24 faults, and 29 of 326 traced test files call a function outside their node reach. Calls in `~H` templates, modules named only in a package's configuration and code run from a string are not followed. Stays open; task 5.2 keeps `module`.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/closure.ex -- `node_selection/2` without its globals branch, walking only the node's reverse edges for a global file
  Caught-by: packages/gatehouse/test/gatehouse/tests/reach_replay_test.exs:144 -- "a fault in a global file is no miss"
  Note: run 2026-12-30 within the limits of SCR-013 (design.md Decision 9): 39 faults, no miss; the one that timed out passes when run alone.
  Verify: `rg -n "39 ran: no miss" openspec/changes/select-tests-by-the-functions-they-reach/design.md`
- [x] 4.2 When task 2.1 of `fix-three-load-and-selection-holes-found-on-1109` has landed, replay its case under `GATEHOUSE_CLOSURE=node`: the change that should reach `CredentialsTest` selects it. Done when design.md records the result; a miss opens a scenario here and a fix. If that task has not landed by group 5, record that in design.md and tick this task with that line.
  {no-behavior: a measurement; no logic}
  Note: 2026-11-17, task 2.1 of `fix-three-load-and-selection-holes-found-on-1109` has not landed (open on `server/main`), recorded in design.md Decision 9.
  Verify: `git show server/main:openspec/changes/fix-three-load-and-selection-holes-found-on-1109/tasks.md` shows 2.1 unticked; `rg -n "Task 4.2" openspec/changes/select-tests-by-the-functions-they-reach/design.md`
- [x] 4.3 Repeat the runtime sample of design.md "Options" over 20 test files from at least eight packages: run each alone and list the repository modules it loaded. Done when design.md records, as `MEASURED <date>`, that every loaded module is in that file's node closure. A module outside it is a hole: add its scenario to `testing/FR-1296` through this change and fix the rule.
  {no-behavior: a measurement; no logic}
  Note: sampled on 2026-11-16 (design.md Decision 9): over 20 test files from ten packages, no module a test file loads beyond its helper's is outside its node closure. A second sample (design.md Decision 9, tree `740ffeb91`) repeated it over 20 other files from ten packages with the same result. Scope: the test files' own reach; whether the platform start runs code of the modules it loads by enumeration is a named separate risk in Decision 9.

## 5. Targets, the default and the record

- [x] 5.1 Re-measure on one tree, with the branch's `packages/gatehouse` in a scratch worktree at `baf90dae`: `mix gatehouse.reach --stats` and `mix gatehouse.affected --since aaee19ef --dry-run` in both modes. Record each in design.md Decision 8 as `MEASURED <date>`, and the line in `docs/agents/measurements.md`. Done when the node selection is under 200 tests (Decision 8, SCR-006). The own reach's and the full closure's p10, p50, p90 and max, the full closure with and without the globals, are recorded with no target.
  {no-behavior: a measurement; no logic}
  Note: measured 2026-11-17 (design.md Decision 8): node 296 of 1612, own reach p50 311, both targets missed; SCR-005 narrows `use Boundary` to 175 and 251. Stays open.
  Note: SCR-004 and SCR-005 accepted on 2026-11-17 by the owner; task 1.5 builds SCR-005, and 4.1 runs after it.
  Note: after task 1.5 (design.md Decision 8): node 175 of 1612, own reach p50 251; the selection target is met, the own reach target is not.
  Note: SCR-006 (accepted 2026-11-17 by the owner) drops the own reach target; the own reach is recorded with no target.
  Verify: `rg -n "175 of 1612" openspec/changes/select-tests-by-the-functions-they-reach/design.md docs/agents/measurements.md` (Decision 8, after SCR-005: node 175 of 1612, under 200; own reach p10 3, p50 251, p90 906, max 1765; full closure p50 1116, 885 without the globals)
- [x] 5.2 Make `node` the default when 4.1 reports no miss and 5.1 is done (Decision 8, SCR-006), and keep `GATEHOUSE_CLOSURE=module` as the way back. Done when `closure_mode_test.exs` grades the default as `node` and `mix precommit` passes. {after: build-one-dependency-graph-from-the-compiler#2.3} {tier: standard}
  Note: a project keeps the module mode by `tests: [closure: :module]` (SCR-013); RESHER needs it (design.md Decision 9).
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/closure_mode_test.exs test/gatehouse/tests/node_key_test.exs`
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/closure.ex -- `mode/2` took `:node` for every unset variable and ignored the setting
  Caught-by: packages/gatehouse/test/gatehouse/tests/closure_mode_test.exs:98 -- "a project keeps the module mode by its setting, and the variable wins"
- [x] 5.3 Write the lines for `docs/agents/gates.md` and `docs/agents/testing-tiers.md`: what a key covers and `GATEHOUSE_CLOSURE`. Done when `rg -n "GATEHOUSE_CLOSURE" docs/agents` finds them and `mix docs.rules` passes.
  {no-behavior: documentation}
  Verify: `rg -n "GATEHOUSE_CLOSURE" docs/agents` finds `gates.md` (what a key covers in each mode) and `testing-tiers.md`; `mix docs.rules` exits 0

## 6. Land

- [ ] 6.1 Land the branch through the landing queue. Done when the landing log shows `mix prepush` green and the next full run on `main` is green or `warned`. {after: build-one-dependency-graph-from-the-compiler#2.3} {tier: standard}
  {no-behavior: a landing}
- [ ] 6.2 Watch the next three full runs of `block-the-next-landing-on-a-red-full-run` after the landing and record in design.md each closure miss and its mode. Done when design.md holds the three results; a miss under `node` sets the default back to `module` and opens a change that widens the rule. {tier: standard}
  {no-behavior: an observation after landing}

## 7. Gates

- [ ] 7.1 Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate select-tests-by-the-functions-they-reach --strict`; verify each exits 0. {tier: standard}
  {no-behavior: gate runs; no logic}
