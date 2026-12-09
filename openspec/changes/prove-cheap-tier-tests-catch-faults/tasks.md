## 1. Assertion check (`verification/FR-9149`)

- [ ] 1.1 {tier: standard} {tokens: 30000} Write `verification/FR-9149/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/caught_by_assertion_test.exs` with fixture test files; then in `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex` refuse `fault_in_test` for a fault path under `test/` and `caught_by_no_assertion` when the scenario's test (by `@tag` or `@describetag`, found through the file's AST) calls no assertion directly or through a helper of the same file or a `test/support` `*Assertions`/`*Case` module.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex -- any call in the test body counted as an assertion.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/caught_by_assertion_test.exs -- `verification/FR-9149/S1` (commit accepted).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex -- helpers of `test/support` ignored.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/caught_by_assertion_test.exs -- `verification/FR-9149/S3` (commit refused).
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/caught_by_assertion_test.exs` green.

## 2. Scoped mutation (`coding-loop/FR-2177`)

- [ ] 2.1 {tier: deep} {tokens: 50000} Write `coding-loop/FR-2177/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/scoped_mutation_test.exs` with a stubbed agent and a stubbed mutate command; then make `--file` repeatable in `packages/gatehouse/lib/gatehouse/mutation/cli.ex` if it is not, add the repair prompt to `packages/lagrange_loop/lib/lagrange/loop/prompt.ex`, the `scoped_mutation:` setting to `packages/lagrange_loop/lib/lagrange/loop/config.ex`, and in the `:scoped_mutation` finish step of `coding-loop/FR-2185`, `packages/lagrange_loop/lib/lagrange/loop/finish/scoped_mutation.ex`, compute the cheap-tier scope (changed `lib` files plus `Fault-injection:` files of ticked cheap-tier and verify tasks) before hand-back, run the mutation under the heavy-run slot, run one test-only repair turn on `standard`, run again, record survivors through `Gatehouse.OpenSpec.MutationRecorder`, and hand back on failure.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/finish/scoped_mutation.ex -- `deep` tasks' files included in the scope.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/scoped_mutation_test.exs -- `coding-loop/FR-2177/S2` (a run for the `deep` lane).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/finish/scoped_mutation.ex -- a repair edit to `lib` kept.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/scoped_mutation_test.exs -- `coding-loop/FR-2177/S1` (`lib/a.ex` changed).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/scoped_mutation_test.exs` green.

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} {tier: gate} Run the gates.
  Verify: `mix format --check-formatted`, `openspec validate prove-cheap-tier-tests-catch-faults --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `mix precommit` green.
