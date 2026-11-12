## Context

The 2026-11-06 run (`MEASURED 2026-11-06`, RESHER `docs/agents/measurements.md` line 68): 4 h 18 min 44 s, 279 per-file `mix test <file> --cover` runs, 8 mutants. The cost scales with the number of test files in the product, not with the size of the diff. The graph selection scales with the diff: `Gatehouse.Tests.Closure.build/2` once, then `affected_in/3` per mutated file (`mutation/runner.ex`, `mutation/cli.ex`).

Measurement to take first (task 1.1): the graph build and `affected_in` time for the same three modules on the RESHER tree, and the count of tests picked against 279.

## Goals / Non-Goals

**Goals:** the step's cost depends on the diff; a hard ceiling; no silent loss of a mutant.

**Non-Goals:** better mutants; a coverage engine.

## Decisions

### D1. Delete the coverage phase, do not hide it

The graph's closure is a superset of what can change a test's outcome (`testing/FR-001`), so a killing test is never missed by it. Coverage can only agree or narrow. A step that keeps both pays for both. Rejected: coverage as the default with the graph as a fast path; that keeps the 4 h cost on the common run.

### D2. Narrowing is one covered run, keyed by tree

`--narrow` runs the picked tests once with coverage, per app, and keeps those that executed a line of the mutated file. Cache key: tree, mutated file, sorted picked set (the same tree key `testing/FR-1217` uses). A second run on the same tree starts no coverage process. Narrowing only runs when the picked set exceeds a count (default 20) because below it the covered run costs about what it saves. The count is a guess until task 2.1 records the measured crossover.

### D3. The ceiling bounds the step, not each mutant

`FR-023` already times each mutant. The step ceiling is wall time for the whole step, default 20 minutes (proposed, a guess: task 3.1 replaces it with a measured value). On reaching it, no new mutant starts, running ones are stopped, and every task whose mutants did not all finish is listed `unchecked` with the count. Time alone neither passes nor fails a task: an `unchecked` task is reported as the record gate already reports a task with no record, not as green.

### D4. Unplaced fallback

A mutated file is unplaced when the graph has no node for it (outside `tests:` sources in `.gatehouse.exs`, generated, or the graph failed to build). Order: (1) test files whose path mirrors the source path (`lib/a/b.ex` to `test/a/b_test.exs`), (2) test files whose text names the module. If either yields files, run them as the picked set and mark the mutant row `placed: fallback`. If neither does, outcome `unplaced`, not `uncovered`: `uncovered` says the graph looked and found no test; `unplaced` says the graph could not look. Rejected: full suite (the 821 s RESHER suite, per mutated file, multiplied); per-file coverage (the bug).

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Gatehouse.Mutation.Runner` selection | Adopted for the record step. |
| `Gatehouse.Tests.Closure` | Adopted unchanged. |
| the product's coverage phase | Deleted. |
| `testing/FR-1217` tree key | Adopted for the cache. |

## Risks

- A dynamic reference the graph cannot see (apply with a built module name) hides a test; the module reads `unplaced` or `survived`, never a false `killed`. Mitigation: `closure: :tree` tag exists for such tests (`testing/FR-001`).
- The 20 minute ceiling may be too low for a large diff; it is a setting, and the run says which tasks it left.
