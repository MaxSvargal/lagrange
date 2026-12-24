## 1. Templates in the closure

- [ ] 1.1 After `select-tests-for-data-files-and-alarm-a-red-proof` task 1.1, write `testing/FR-1639/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/closure_templates_test.exs`, on a two-package tmp fixture built like that change's `closure_priv_test.exs`, with `settings:` holding `template_roots:`; S1 red on that base (the `pay` test is not selected). Then add `template_roots:` to `Gatehouse.Tests.Settings`, the reader index and cause of design D1 to the priv selection of `Gatehouse.Tests.Closure` for both graph modes, and `template_roots: ["priv/templates"]` to `.gatehouse.exs`. {tokens: 50000} {tier: standard}
  Fault-injection plan: resolve literals against every package's root instead of the source's own; S2 gains a `reader` cause when another package has a `plans.ex`. Second: select only tests that hold the literal themselves; S1's `pay` test is not selected.
  Oracle: S1 asserts the exact selected set and cause (two tests, not the third), so a rule that selects every test on any template change fails; S2 asserts that only the package cause remains.
  Verify: `mix test test/gatehouse/tests/closure_templates_test.exs test/gatehouse/tests/closure_priv_test.exs test/gatehouse/tests/closure_test.exs` in packages/gatehouse; then MEASURED on this tree, `mix gatehouse.affected --since HEAD --dry-run --explain` after touching `subscriptions/domain.ex` selects `packages/lagrange_payments/test/mix/tasks/lagrange_payments_install_test.exs` with a `reader` cause, recorded in `docs/agents/measurements.md`.

## 2. Recording and the golden check

- [ ] 2.1 After 1.1, write `testing/FR-1640/S1` to `S3` first in `packages/gatehouse/test/mix/tasks/gatehouse_golden_record_test.exs`, on the fixture of 1.1 with two golden tests; red on the base (the task does not exist). Then add `mix gatehouse.golden.record` (design D2) and the golden check (D3) wired into the diff planner beside the affected tests. {tokens: 60000} {tier: standard}
  Fault-injection plan: drop the guard of D2; S2 records and fails. Second: let the check compare only file names, not the selected writer; S3 passes the hand edit and fails.
  Oracle: S1 compares each golden with what its test renders by running the test without `GOLDEN_RECORD` afterwards (green), not with a stored text; S2 asserts the golden bytes are unchanged.
  Verify: `mix test test/mix/tasks/gatehouse_golden_record_test.exs` in packages/gatehouse; S1 to S3 red on the base.

## 3. One format for templates

- [ ] 3.1 First MEASURE which invocation diverges: format `packages/lagrange_gen/priv/templates/subscriptions/domain.ex` named alone with and without `--no-compile`, through `--stdin-filename`, and with the whole project; record each result in design Evidence and `docs/agents/measurements.md`. Then write `verification/FR-9108/S1` and `S2` first in `packages/lagrange_gen/test/lagrange_gen/template_format_test.exs`; S1 red on the base. Then add the `locals_without_parens` of design D4 to `packages/lagrange_gen/priv/templates/.formatter.exs` (and to any other `priv/templates/.formatter.exs` S1 names). {tokens: 45000} {tier: standard}
  Fault-injection plan: remove `resource: 1` from the list; S1 fails naming `subscriptions/domain.ex`. Second: compare each template with itself instead of with the whole-project result; S2 passes and fails.
  Oracle: S1 compares two real formatter runs, not a stored text, so a template that both runs agree on passes whatever its style; S2 asserts the template path and the local by name.
  Verify: `mix test test/lagrange_gen/template_format_test.exs test/lagrange_gen/templates_test.exs` in packages/lagrange_gen; `mix format --check-formatted packages/lagrange_gen/priv/templates/subscriptions/domain.ex` exits 0.

## 4. Gates

- [ ] 4.1 Run `openspec validate check-every-golden-a-generator-renders --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Verify each exits 0 for this change. {no-behavior: gate runs} {tokens: 5000} {tier: standard}
