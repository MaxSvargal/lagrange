## Decisions

The canary splits its steps in two. `deps.get` and `compile --warnings-as-errors` are setup. A product that cannot fetch or compile has nothing left to check, so the first of them to fail ends that product, as before. `usage_rules.sync`, `precommit --all` and `test` are checks. Each runs after a clean compile whatever the others returned, and the product's line names every failed one.

Setup fetches dependencies twice, once in the dev env and once in the test env. A product's path dependencies on Lagrange packages carry `env: Mix.env()`, so their `only: :test` children, such as `lazy_html` and `phoenix_test`, are fetched only under the test env. `precommit` and `test` run there. The first canary run of this change failed both products on that before any check ran. The old canary stopped earlier, so it never got that far.

The canary runs `mix test` itself instead of relying on a product's gate to run its suite. Reelsberry's `precommit` has no test step. Axonn's gate skips the steps that need a failed one, so a stale generated file there hides every test. Running the suite directly gives the same answer for every product whatever its gate holds. When a product's precommit also runs tests, they run twice on a push. That cost is accepted until a product's suite makes the step too slow.

`usage_rules.sync` stays ahead of `precommit`, because a product's skills check reads what it writes. A failed sync no longer stops the precommit, which then reports the stale skills itself.

Blocking is data in `ops/canary.exs`, a `blocking: true` beside a product's `git:` and `ref:`. `Ops.Canary.report/2` returns `{:error, lines}` when a blocking product failed or was not fetched, which `Gatehouse.Gates.attempt/2` records as a failed step. A blocking product that cannot be fetched fails rather than skips, because a check that blocks fails when it cannot reach its verdict (`testing/FR-924`). A product that is not blocking keeps today's `warned` and `skipped` outcomes (`testing/FR-923`).

Enforcement: `ops/test/canary_test.exs` builds fixture products whose `precommit` and `test` aliases fail or record that they ran, and checks the lines, the outcome and that the suite ran after a failed precommit.

## Reuse record

- `Ops.Canary.named/2`, which already turns a product's `precommit: N failed` line into the failed step names.
- `Gatehouse.Gates.attempt/2`'s `{:error, message}` outcome for a failing step.
- The fixture products of `ops/test/canary_test.exs`, each given a `test` alias.

## Alternatives

- A gatehouse option that makes a gate run every step after a failure. It changes what every product's gate means to fix one caller, and Reelsberry would still run no tests.
- Reading the steps of a product's gate from its ledger and running only the blocked test steps. It depends on each product naming its test steps the same way, for a saving only when the precommit fails.
- Making the canary blocking for every product now. Both products were failing for reasons unrelated to Lagrange, so it would have stopped every push.
