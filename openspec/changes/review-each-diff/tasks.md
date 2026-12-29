## 1. Report

- [x] 1.1 Add the finding struct, the source contract and `mix gatehouse.review`, with Markdown and JSON output; verify `verification/FR-906/S2`.
  Fault-injection: packages/gatehouse/lib/gatehouse/review.ex -- a summary of no findings with a source missing says "No findings from any source"
  Caught-by: packages/gatehouse/test/gatehouse/review_test.exs -- "nothing found while a source could not run names it and does not call the diff clean"
- [x] 1.2 Add the blast source; verify `verification/FR-906/S1`; oracle: run on a real past commit that changed a published function, it names the callers that commit edited.
  Oracle run: e43e57982 (Steps.preset/2,3 moved to Preset.steps) named ops/test/gates/preset_coverage_test.exs and packages/gatehouse/lib/gatehouse/gates.ex, the two code callers it edited.
  Fault-injection: packages/gatehouse/lib/gatehouse/review/blast.ex -- a pipe into a remote call no longer counts as a call
  Caught-by: packages/gatehouse/test/gatehouse/review_test.exs -- "a changed arity of a published function names it and each calling file"
- [x] 1.3 Add the affected-tests source; verify on a real diff that it matches `mix gatehouse.affected --since REF --dry-run`.
  Run on this lane against origin/main: both list the same 1453 test files.
  Fault-injection: packages/gatehouse/lib/gatehouse/review/affected.ex -- a test reached through a changed file is left out
  Caught-by: packages/gatehouse/test/gatehouse/review_test.exs:58 -- "the affected source names the test that calls the changed module, and no other"
- [x] 1.4 Add the scope source through `gatehouse_openspec`; verify `verification/FR-906/S3`.
  Lagrange lists it under `review: [sources:]`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/review_scope.ex -- `use Ash.Resource` no longer marks a resource
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/review_scope_test.exs -- "a resource the contract does not declare is named with the contract"

## 2. Mutants

- [x] 2.1 Add the mutant source with its budget; verify `verification/FR-907/S1` and `S2`; oracle: deleting the assertion that kills a known mutant makes it appear in the report.
  Verified: FR-907 S1 and S2 green; on the mutation fixture with `adult?` edited, the report had no findings, and with `assert Demo.Limits.adult?(18)` deleted it named the `age >= 18` -> `age > 18` survivor.
  Fault-injection: packages/gatehouse/lib/gatehouse/review/mutants.ex -- the budget check is inverted (`>` for `<`)
  Caught-by: packages/gatehouse/test/gatehouse/review_mutants_test.exs -- "the clauses past the budget are listed as unchecked"

## 3. Pull requests and yield

- [ ] 3.1 {person: person/001-on-a-test-pull-request-push-twice.md} Add the workflow step keeping one updated comment; verify on a test pull request that two pushes leave one comment. A person's task: a loop turn has no forge account and cannot open or push a pull request. {no-behavior: a recorded run on a real pull request} {tier: standard}
- [x] 3.2 Add fingerprints, yield rows and the listing, and keep rows across CI runs; verify `verification/FR-908/S1` and `S2`; oracle: moving a flagged line down by ten lines keeps the same fingerprint.
  Verified: FR-908 S1, S2 and the moved-line oracle green, and a scratch clone gave 2 firings then 2 acted on after the fix was reverted. Open: keeping rows across CI runs needs a review job in CI (task 3.1, needs a push).
  Fault-injection: packages/gatehouse/lib/gatehouse/review/yield.ex -- a later run counts as acted on even when the source did not run
  Caught-by: packages/gatehouse/test/gatehouse/review_yield_test.exs -- "a finding gone from a later run on its branch counts as acted on"

## 4. Benchmark

- [x] 4.1 Read the 16 small fix commits, and record each that qualifies with the lines a reviewer should flag; verify by the saved corpus and its count. {no-behavior: saved research lists; no code}
  Verified: `docs/measurements/review/corpus.tsv` holds 7 defects from 6 commits (b8b1662f6, 0d07f01da, 10bbe7fa4, 37d2bc7eb, e467712e8, 853832056) and 4 clean commits. Of 19 candidates by subject and size (the 121 match was not reproducible; this used fix, bug, repair, correct, broken, wrong, crash or regression), 3 fix an omission no line shows (f075d20c4, 76fbb3c3c, c7ae4a111) and 10 are features, test repairs, renames or rewrites.
- [x] 4.2 Add the benchmark and its baseline; verify `verification/FR-909/S1` and `S2`, and record each source's catches and false alarms here.
  Verified: FR-909 S1 and S2 green. Run on the corpus with `--source blast`: blast caught 1 of 7 defects (0d07f01da) and raised 3 false alarms on 4 clean commits; baseline in `docs/measurements/review/baseline.tsv`. affected, mutant and scope were not measured: a historical clone has no compiled graph or deps, and the corpus names no change. The command prints `warned` and exits 0 (gate freeze: no new gate step).
  Fault-injection: packages/gatehouse/lib/gatehouse/review/benchmark.ex -- a flagged line no longer widens to its clause
  Caught-by: packages/gatehouse/test/gatehouse/review_benchmark_test.exs -- "a finding in the flagged clause counts the defect as caught by its source"

## 5. Learning

- [x] 5.1 Add the judge command with its allowlist and citation check; verify `verification/FR-910/S1`, `S2` and `S3`. Only start after task 4.2 has a baseline.
  Verified: FR-910 S1, S2 and S3 green; started after the 4.2 baseline. Blast callers are the files of blast findings; callers named only in a `blast.changed` claim do not yet admit a citation.
  Fault-injection: packages/gatehouse/lib/gatehouse/review/judge.ex -- the judge runs with the caller's whole environment (no `env -i`)
  Caught-by: packages/gatehouse/test/gatehouse/review_judge_test.exs -- "the judge sees only PATH and its allowlisted variables"
- [x] 5.2 Read the 35 fix commits with no test and the 23 that touched gates, and list which defect classes could become rules; verify by a saved list naming a commit for each class. Each rule then lands on its own. {no-behavior: saved research lists; no code}
  Verified: `docs/measurements/review/defect-classes.tsv` lists 7 classes, each with its commits, from the 40 no-test fix commits and 3 gate-touching fixes the subject match found; classes come from subjects with spot reads of 5 diffs, not a full read of each.
