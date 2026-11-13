## Context

`Gatehouse.Mutation` plans and runs mutants (`verification/FR-020` to `FR-028`); `Gatehouse.Mutation.Report.score/1` already computes caught over scored; `Gatehouse.Steps` builds gate steps by name; a scalar ceiling file is read through `Gatehouse.Bookkeeping`'s loaders. What is missing is a verdict from share and row, a step that returns it, and two settings.

### Audit (read 2026-11-14)

- `Gatehouse.Mutation.CLI` documents "Exits non-zero only on a usage error; a survivor is not one", and `Gatehouse.Mutation`'s moduledoc says it is "Not a step of any gate".
- `Mix.Tasks.Gatehouse.Mutate` only calls `CLI.main/1`. No step in `Gatehouse.Steps` or `Gatehouse.Preset` names it.
- `Gatehouse.OpenSpec.TaskLedger.missing/3` already requires each line of `tick_requires` on a task ticked in an agent's diff, shaped `<path>[:line] -- <what>` with the path under the root, and honours `{no-behavior: reason}`. `MutationRecorder` writes exactly that shape.

## Decisions

### D1. The step is built in and opt-in

`Gatehouse.Steps.step(:mutation_ceiling)` returns a `Gatehouse.Step` named `mutation_ceiling`, with `suites: true` (it runs test suites) and `slot` of the suites' kind so it shares the machine's seats. A product lists it: `gates: [preset: :product, prepush: [:mutation_ceiling]]`. `Gatehouse.Preset` is not changed, and S5 of `FR-1214` guards that. Its fix text: add a test that fails when the survivor's operator is applied, or `mix gatehouse.mutate --to-task CHANGE --mutant ID`.

### D2. The verdict is a pure function

`Gatehouse.Mutation.Ceiling.verdict(mutants, row)` returns `{:ok | :fail | :warned, share, survivors, notes}`. Share is `1 - Report.score` over all mutants (so `invalid` and `not_run` are not scored); `nil` score (nothing scored) is share 0 and, with no `not_run`, `:ok`. Comparison is on the three-decimal rounded-up share against the row, so `0.2041` against `0.205` passes. The step and `--check` call this one function.

### D3. The row is a scalar file, written downward

The file holds one decimal such as `0.205`. `--write-ceiling` is only valid with `--all`, because a diff's share says nothing about the tree's. Rounding up (not to nearest) means the row is never below the measure it was written from. A write never raises; to raise a row a person edits the file, as the other ceilings.

### D4. Not `testing/FR-059`

`testing/FR-059` says a ceiling overflow is reported and never fails a gate. The survivor row is a floor on test strength, the kind of check FR-059's second paragraph keeps failing ("a check that grades correctness"). `give-every-ratchet-an-owner-and-an-end` is rewriting FR-059 in a draft, and a second MODIFIED copy would collide at archive. This change leaves FR-059 alone; `FR-1214` states the failure itself. If the owner prefers the paragraph name the step, it is a one-line follow-up after that change archives. The file is named by `ceiling:` and a product should not give it the suffix `.ceiling`, which FR-059 reads; RESHER renames it with the move (Consumers).

### D5. Environment

`env:` already prepends pairs to every suite's environment (`base_env/4` in the runner). `partition_suffix:` adds one pair, `{"MIX_TEST_PARTITION", System.get_env("MIX_TEST_PARTITION", "") <> suffix}`, after the project's `env:` so it wins. `jobs:` becomes the default of `--jobs`. RESHER's pool size stays an `env:` pair (`RESHER_TEST_POOL_SIZE`).

### D6. RESHER's records task is configuration

`tick_requires: ["Fault-injection:", "Caught-by:"]` gives the check `mutants.records` does for new ticks. See Q1 of the proposal for the archive sweep it does not give.

## Fault-injection plan

Each task below names the edit that must turn a test red. Tests use a fixture project (`test/fixtures/mutation_project.exs`, as `mutation_test.exs` does) with a stub suite, and call the pure verdict directly where no suite is needed.

## Measurements

- Not measured: RESHER's survivor share under Lagrange's operators versus `muex`'s. Task 3.1 measures it on the first run and records it with `MEASURED <date>`.
