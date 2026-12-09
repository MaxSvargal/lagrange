## ADDED Requirements

### Requirement: `coding-loop/FR-2177` - lanes of cheap tiers get a scoped mutation run

Unless `loop: [scoped_mutation: false]` is set, before a lane hands back, the loop SHALL compute the mutation scope: the `lib` paths changed by commits of tasks whose last tier was `standard` or `mechanical`, together with the `lib` paths named on `Fault-injection:` lines of tasks ticked by such commits or by a `verify` turn (`coding-loop/FR-2174`), intersected with the product's `mutation: [sources:]`. When the scope is not empty, the loop SHALL run `mix gatehouse.mutate --base <lane base>` with one `--file` per scoped path, under the heavy-run slot, and record a `scoped_mutation` event with the counts.

When mutants survive, the loop SHALL run one `mutation_repair` turn on the `standard` entry with the survivors. The runner SHALL keep the turn's edit only if it touches test files alone, and SHALL then run the scoped mutation again. Mutants still surviving SHALL be recorded as tasks by `Gatehouse.OpenSpec.MutationRecorder`, and the hand-back SHALL go ahead. A run that fails or times out SHALL be recorded as `scoped_mutation_failed`, and the hand-back SHALL go ahead.

#### Scenario: a survivor gets a test-only repair {#coding-loop/FR-2177/S1}
- **GIVEN** a lane whose task 1.1 last ran on `standard` and changed `lib/a.ex`, a product with `mutation: [sources: ["lib/**/*.ex"]]`, and a scoped run where one mutant survives
- **WHEN** the lane reaches hand-back
- **THEN** `mix gatehouse.mutate` ran with `--file lib/a.ex`, a `mutation_repair` turn ran on the `standard` entry, and a repair edit that changed `lib/a.ex` was discarded

#### Scenario: a verified task's fault file is mutated {#coding-loop/FR-2177/S4}
- **GIVEN** a lane whose only commit is a `verify` turn ticking a task with `Fault-injection: lib/resher/tenancy/extension.ex -- ...` and no `lib` change
- **WHEN** the lane reaches hand-back
- **THEN** `mix gatehouse.mutate` ran with `--file lib/resher/tenancy/extension.ex`

#### Scenario: deep work and products without sources skip the run {#coding-loop/FR-2177/S2}
- **GIVEN** a lane whose only task ran on `deep`, and a second lane of `standard` tasks in a product without `mutation: [sources:]`
- **WHEN** each lane reaches hand-back
- **THEN** no scoped mutation runs for either

#### Scenario: remaining survivors are recorded, not refused {#coding-loop/FR-2177/S3}
- **GIVEN** a mutant that survives the repair turn
- **WHEN** the second scoped run ends
- **THEN** the mutation recorder writes it as a task of the change, and the lane hands back
