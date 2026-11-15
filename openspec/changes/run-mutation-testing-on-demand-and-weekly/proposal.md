## Why

On 2026-11-14 a RESHER `prepush` with its mutation step (`mutants.check`, driving the `muex` package) ran 10 h 22 min, 2430 mutant runs over 31 files, and did not finish (`MEASURED 2026-11-14`, `docs/agents/measurements.md`). It was cancelled as a blocker. On 2026-11-06 the same step took 4 h 18 min 44 s for three modules (`MEASURED 2026-11-06`, RESHER `docs/agents/measurements.md` line 68). The owner decided the same day: mutation testing does not run in any gate at this scale. It runs targeted during development, on request, and on a weekly schedule, only over the places worth it. `muex` is dropped for its speed and the fixes it needed; its useful ideas are borrowed here.

Two approved, unstarted changes went the other way and are withdrawn by this one:

- `gate-on-a-mutation-survivor-ceiling` (`verification/FR-1214` to `FR-1216`) adds a `mutation_ceiling` gate step and relaxes `verification/FR-020` to allow it.
- `pick-a-mutants-tests-from-the-source-graph` (`verification/FR-1204` to `FR-1207`) speeds up the product's record step, a gate step, inside `gatehouse_openspec`.

Their good parts move here: the `partition_suffix:` and `jobs:` settings (from `FR-1216`), the covered run cached by tree (from `FR-1205`), and a wall-time ceiling (from `FR-1206`, now a budget of a run, not of a gate step).

What the engine (`Gatehouse.Mutation`, `verification/FR-020` to `FR-028`) lacks today, read 2026-11-14 on 21c70d247:

- **A silent all-survived run.** The mutant reaches the suite only through a line in the app's test helper (`Code.require_file(System.get_env("GATEHOUSE_MUTANT"))`, or `LagrangeTestKit` start). A product without it runs every mutant against the original code, and every mutant reads `survived`.
- **Every mutant runs every picked test file,** and every run starts from nothing: an unchanged function is mutated again on each run, and nothing bounds a run's wall time.
- **Operators are fixed and miss the places that matter.** `Decimal` money arithmetic and comparison, and an Ash resource's declarations (policies, `expr` filters, `allow_nil?`, changes and validations), live outside the operators or outside `def` bodies.
- **No focus and no schedule.** Nothing names the money, quantity, tenancy, policy and state-machine code worth the cost, and no host runs it on its own.
- **An equivalent mutant is reported forever.** `--accept` (`verification/FR-026`) writes a line under a task, but the next run reports the same survivor again.

## What Changes

- **No gate runs mutation (`verification/FR-020`, modified).** The rule is kept and widened to built-in steps and presets; the weekly unit is the only invoker besides a person or an agent, and it writes no red verdict.
- **Own database and jobs (`verification/FR-1259`).** `mutation: [partition_suffix:, jobs:]`.
- **A missing loader stops the run (`verification/FR-1260`).** The baseline loads a probe that writes a marker; no marker, the app's mutants are `not_run` with reason `loader`, the output names the helper and the line to add, and the task exits 1.
- **Speed.** Each mutant runs only the test files that executed its clause, from one covered baseline cached by the tests' closure keys (`verification/FR-1261`). An outcome is cached by the clause and its tests, so an unchanged function is not mutated again (`verification/FR-1262`). `--budget-minutes` stops a run cleanly and reports what ran (`verification/FR-1263`).
- **Operators.** `mutation: [operators:]` with presets `:default`, `:decimal`, `:ash`, and an `arid:` list that keeps log and telemetry calls unmutated (`verification/FR-1264`); `Decimal` operators (`verification/FR-1265`); the Ash preset over an Ash resource's module body, recompiled as the whole module (`verification/FR-1266`).
- **Focus and schedule.** `mutation: [focus:]` narrows the diff scope and names what `--focus` and `--rotate` mutate (`verification/FR-1267`); `--rotate` takes the least recently mutated focus units within the budget, with history under `_build` (`verification/FR-1268`); a `lagrange_host` `loop_host` weekly user timer runs it on the loop host and files survivors as keyed inbox items through `--to-inbox` (`verification/FR-1269`).
- **Equivalent mutants (`verification/FR-1270`).** `--equivalent ID --reason TEXT` writes a keyed accept row; the mutant is then not run and not reported, only counted, and a stale row is named.
- **In-task mutation by the implementer (amended 2026-11-14 on the owner's request).** `--tests`, `--budget-seconds` and one warm covered baseline per task (`verification/FR-1273`); `--tally CHANGE/TASK` writes `Mutants: K killed, S survived, E equivalent, T s` under the task, which the tick check accepts and never requires (`verification/FR-1274`); a behaviour task of a `coupled` or `critical` change gets `mutation B s` in its coder prompt's budget, B the smaller of 300 s and a tenth of the loop's median task time, and `lagrange-lane-protocol` says when and how to run, kill or accept each survivor in the same task, and skip on budget without blocking (`verification/FR-1275`); `mix lagrange.loop metrics` gains weekly mutation rows, and a share over 10% opens one orchestrator item (`verification/FR-1276`). It stays the implementer's own step: no gate, hook or runner check starts it (`verification/FR-020`).
- **Withdrawn:** `gate-on-a-mutation-survivor-ceiling` and `pick-a-mutants-tests-from-the-source-graph` are deleted, as the repository withdraws an approved change (`cut-the-prepush-wall-time`, 79553fd4a). `keep-one-copy-of-the-tooling` drops `mutants.check` from the tasks it moves into `gatehouse_openspec`: the product deletes it instead. `derive-verification-from-declarations` gets `scr/001`: its `verification/FR-1241` names the withdrawn ceiling step.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-020` (modified); `verification/FR-1259` to `verification/FR-1270` and `verification/FR-1273` to `verification/FR-1276` (added).

## Impact

- `packages/gatehouse`: `Gatehouse.Mutation` (settings `partition_suffix:`, `jobs:`, `operators:`, `arid:`, `focus:`, `cache_days:`, `accepted:`, `inbox:`), `Gatehouse.Mutation.CLI` (`--budget-minutes`, `--budget-seconds`, `--tests`, `--tally`, `--no-narrow`, `--no-cache`, `--operators`, `--focus`, `--all-changed`, `--rotate`, `--equivalent`, `--to-inbox`), `Gatehouse.Mutation.Runner` (probe, covered baseline kept per test file, narrowing, budget), `Gatehouse.Mutation.Scope` (focus, DSL sections), `Gatehouse.Mutation.Operators` (sets, arid, Decimal), new `Gatehouse.Mutation.Ash`, `Gatehouse.Mutation.Cache`, `Gatehouse.Mutation.History`, `Gatehouse.Mutation.Accepted`, `Gatehouse.Mutation.Mutant` (stable key, reason).
- `packages/lagrange_loop`: new `Lagrange.Loop.MutationInbox` (a `Gatehouse.Mutation.Recorder` over `Lagrange.Loop.Inbox.open/2` and `close/3`); `Lagrange.Loop.Runner` (the mutation budget B, the `Mutants:` figures in the `closed` outcome, the `mutation_share` item), `Lagrange.Loop.RolePrompt` (`mutation B s` in the budget field), `Lagrange.Loop.Status` and `mix lagrange.loop metrics --mutation` (week rows).
- `packages/lagrange_host`: `loop_host` role (`tasks/mutation_weekly.yml`, two unit templates, `files/lagrange-mutation-weekly`, defaults).
- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.MutationRecorder` gains `--tally` (the record lines of `verification/FR-025` and `FR-026` stay as they are); `Gatehouse.OpenSpec.TaskLedger` parses the `Mutants:` line's form; the shipped skills `lagrange-lane-protocol` (`SKILL.md`, `references/handback.md`), `lagrange-orchestrator` (`references/lanes.md`) and `lagrange-reviewer` (`references/checks.md`) name the in-task step.

## Non-Goals

- A survivor-share ceiling, a mutation score target or any gate on mutation results (see design, best practices).
- Moving RESHER's `mutants.check` into the platform. RESHER deletes it (Consumers).
- A coverage engine beyond the one covered baseline record per test file; line-level selection is only a narrowing of the closure's choice (`testing/FR-001`).
- Mutating macros, `defmacro` bodies, or other Spark DSLs than `Ash.Resource`. A later preset can follow the same module-body route.

## Metric

- Mutation minutes inside any gate of a Lagrange product: RESHER 622+ (cancelled) on 2026-11-14; target 0.
- Test processes started by a second run over an unchanged tree: today one per mutant plus one baseline per file; target 0 (`verification/FR-1262/S1`, `FR-1261/S3`).
- Weekly run wall time on the loop host: bounded by `lagrange_loop_mutation_budget_minutes`; the first run records its measured mutant rate (task 6.3).
- In-task mutation share of task wall time, per ISO week (`mix lagrange.loop metrics --mutation`): today no in-task run; target under 10%, with each task at most 300 s (`MEASURED 2026-11-14` smoke on `Resher.Clock.travel/2`: 305 s cold). Also read weekly: seconds per task, tasks skipped by budget, survivors found and killed, and tasks without a line (task 8.6 records the first week).

## Consumers

- RESHER: deletes `tools/gates/mutants.ex`, `mutants_muex.ex`, the tasks `mutants.check`, `mutants.full`, `mutants.records` and the `muex` dep; removes the step from `prepush`; sets `mutation: [focus: [...], operators: [:default, :decimal, :ash], partition_suffix: "_mutants", jobs: 4]`; keeps `openspec: [tick_requires: ["Fault-injection:", "Caught-by:"]]` for the records check; marks its loop-host row `mutation: true`.
  Cost: its prepush loses its slowest step and its survivor ceiling file; survivors arrive weekly as inbox items instead of red prepushes.
  Escape hatch: `mix gatehouse.mutate --focus --budget-minutes N` on request, or any named scope.
- Every product's loop agents (RESHER first): a behaviour task of a `coupled` or `critical` change spends up to its `mutation B s` on its own changed functions and leaves a `Mutants:` line; RESHER's `tick_requires:` needs no change, since the line is accepted, not required.
  Cost: at most 300 s per such task, about a tenth of its time; a skip on budget costs nothing.
  Escape hatch: `Mutants: skipped (budget), 0 s` by hand when the task cannot afford a run.
- Axonn and Reelsberry: nothing changes until they set `focus:` or mark a row; a helper without the loader now gets an error instead of all-survived.
  Escape hatch: not needed.

## Overlap checked

- `gate-on-a-mutation-survivor-ceiling`, `pick-a-mutants-tests-from-the-source-graph`: withdrawn here; their ids `verification/FR-1204` to `FR-1207` and `FR-1214` to `FR-1216` are not reused.
- `keep-one-copy-of-the-tooling` (approved): amended, `mutants.check` row removed from design D2 and the proposal.
- `derive-verification-from-declarations` (approved): `verification/FR-1241` puts kit sources under the ceiling step; `scr/001` proposes kit sources as default focus with weekly survivors instead.
- `schedule-gate-work-by-measured-cost` (draft) names `mutants.check` only as a RESHER cost; nothing to change.
- `openspec/adr/0014-derive-verification-from-declarations.md` cites the ceiling change; an ADR is a decided record, left as is.
- `run-the-loop-the-same-on-every-host` (approved): `coding-loop/FR-143` lists the budget field's parts; `mutation B s` is one more part of that one line, adds no line and keeps the 25-line limit (task 8.3 verifies with `coder_prompt_test.exs`).
- `coding-loop/FR-275` (`metrics`): its day rows and `--json` stay as they are; the week rows print after them and under `--mutation --json` only.
