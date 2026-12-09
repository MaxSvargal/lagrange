## Context

Two places see a task's fault plan:
- `Gatehouse.OpenSpec.TaskCommit` checks that a ticked task carries `Fault-injection:` and `Caught-by:` lines (`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex:35`).
- `Gatehouse.Mutation` (`mix gatehouse.mutate [--base REF] [--file PATH] ...`, `packages/gatehouse/lib/gatehouse/mutation/cli.ex:8-9`) mutates the sources and runs the tests that load them. `Gatehouse.OpenSpec.MutationRecorder` turns survivors into tasks.

Products run mutation as a finish step for `critical` changes only (RESHER `.gatehouse.exs`: `finish: [critical: ["mix gatehouse.mutate"]]`).

## Evidence

- RESHER 08/8.5, 2026-12-09, sonnet at medium effort: the recorded fault broke a fixture. The test went red in setup, and the recorded `Caught-by` names that test.
- The task commit accepted the record, because it checks only that the lines exist.
- The same task on opus: it rejected two faults that went red only in setup, and recorded a fault that a database-level assertion caught (Ash tenant filter and row level security both broken). It took 110k tokens and 782 s, against sonnet's 89.7k and 190 s.
- The textual check of `verification/FR-9149` would accept sonnet's record: the cited test has assertions, and it went red in setup. Only a mutation of the fault's file tells the two apart. That is why the scope includes the files on `Fault-injection:` lines, even when the lane changed no `lib` code.

## Decisions

- **The assertion check is textual and local.** The check reads the `Caught-by` file and finds the `test` or `describe` block whose tags name the scenario: `@tag scenario: "<id>"` directly above the test, or in a `@describetag`. It then looks for an assertion call inside that test's `do ... end`, using the Elixir AST of the file, not a regex.
  - A helper that asserts for the test still counts when it is called in the body and defined in the same file or in a `test/support` module whose name ends in `Assertions` or `Case`.
  - A helper outside those places does not count. The fix the refusal names is to call the assertion in the test.
- **A fault path under `test/` is refused.** A fault breaks production code. Breaking a fixture proves nothing about the rule.
- **The mutation scope is the cheap-tier diff plus the fault files.** Files are the `lib` paths changed by commits of tasks whose last tier was `standard` or `mechanical`, and the `lib` paths on `Fault-injection:` lines those tasks or verify turns ticked, intersected with the product's `mutation: [sources:]`. `--base` is the lane's base. With no files, there is no run.
- **One repair turn on `standard`.** The repair turn gets the survivors (file, line, mutation) and may edit only test files. That keeps a repair from weakening the code to kill a mutant. The runner discards an edit that touches `lib`. Sonnet repairs a haiku `mechanical` task's tests, because haiku wrote the weak test.
- **Survivors after the repair are recorded, not refused.** `MutationRecorder` writes them as tasks of the change, and the hand-back goes ahead. The reviewer sees them in the hand-back.

## Risks / Trade-offs

- [A test asserts through a helper the check does not see] -> the refusal names the line. The fix is a direct assertion or a helper in an `*Assertions`/`*Case` module. The override metric watches for false refusals.
- [Mutation is slow on a large diff] -> the scope is cheap-tier files only, and it runs with the mutation tool's own `--timeout`. The wall-time guard is the stop condition.
- [Equivalent mutants] -> recorded as tasks. A person or a later turn closes them as equivalent, as today.
- [A product without mutation sources] -> no scoped run, and the assertion check still applies.

## Forward review

### Related changes

- `declare-each-turn-kind-once`: depended on. Mutation repair lands as a turn kind.
- `declare-the-lane-finish-steps`: depended on. The scoped mutation lands as its `:scoped_mutation` finish step, with no runner code.
- `route-each-task-by-its-tier`: depends. It records each task's last tier.
- `check-a-task-is-ready-before-its-turn`: independent. Its verify turn's fault results pass through the same assertion check.

### Options

Two-way door: `loop: [scoped_mutation: false]` turns the run off. The assertion check has no switch, because a fault plan that cannot catch the fault is wrong under every tier.

### Load and time budget

- One AST parse per `Caught-by` file at task commit.
- One mutation run per lane with cheap-tier `lib` changes, bounded by the guard.

### Complexity

Linear in the tests of the named files, and in mutants of the changed files.

### Resource bounds

Mutation runs in the lane's worktree under the heavy-run slot, as the finish step does.

### Recursion and re-entry

One repair turn per lane. Its survivors are recorded and never trigger another run.

### Failure and degraded mode

- A mutation run that fails or times out is recorded as `scoped_mutation_failed`, and the hand-back goes ahead.
- A `Caught-by` file that does not parse is refused, naming the parse error.

### Security and tenancy

No tenant data. The repair turn writes only tests.

### Public interface

- The task-commit refusal kinds `fault_in_test` and `caught_by_no_assertion`.
- The `scoped_mutation` and `mutation_repair` events.
- `loop: [scoped_mutation: false]`.

### Observability

Metric `surviving_mutants_per_cheap_task`, from `scoped_mutation` events:
- Baseline: the first two weeks after landing.
- Target: survivors after the repair turn fall by half between the first and the third two-week window.
- Guards:
  - p90 added wall time per lane at or below 10 minutes;
  - repair tokens below 25% of the lane's coder tokens;
  - zero person overrides of `caught_by_no_assertion`.

If the wall-time guard fails two weeks running, the scope narrows to `mechanical` tasks.

### Second and third step

If survivors stay low for `standard`, its scoped run can drop to a sample of lanes.

### Grounding

`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex:35`,
`packages/gatehouse/lib/gatehouse/mutation/cli.ex:8-19`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/mutation_recorder.ex`.
