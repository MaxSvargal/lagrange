## 1. Every check runs after a clean compile

- [x] 1.1 Split `Ops.Canary`'s steps into setup, which stops a product, and checks, which each run whatever the others did, and add `test`; verify `testing/FR-295/S3`; oracle: a fixture whose precommit and suite both fail is reported with both, and its suite runs after a failed precommit.
  Fault-injection: ops/lib/canary.ex -- kept only the first failed check in build/2
  Caught-by: ops/test/canary_test.exs -- "a product's suite runs and is reported when its precommit fails"

- [x] 1.2 Fetch dependencies in the test env too during setup; verify by running `MIX_ENV=test mix deps.get` in the Reelsberry clone; oracle: `lazy_html`, missing under `precommit` and `test` in the first real run, is fetched.

## 2. A product can block the push

- [x] 2.1 Read `blocking:` from `ops/canary.exs` and return `{:error, lines}` when a blocking product failed or was not fetched; verify `testing/FR-295/S4`; oracle: the same failing fixture warns without `blocking:` and fails with it.
  Fault-injection: ops/lib/canary.ex -- made outcome/1 never return `{:error, _}` for a blocking product
  Caught-by: ops/test/canary_test.exs -- "a blocking product that fails fails the step", "a blocking product that cannot be fetched fails the step"

## 3. The real products

- [x] 3.1 Run `mix lagrange.canary` at this checkout and record each product's line in the PR; oracle: each product's line names its `test` step's result.
  Result at c4e68b03: `fail axonn precommit: assets.stale, graph, openspec.ash.sync, test`, with Axonn's suite at 244 of 247 tests; `fail reelsberry precommit: host playbook, test`, with Reelsberry's suite stopped building its test database template on a lock mismatch.

- [x] 3.2 Confirm the canary runs a product's `graph` and `framework_tier` steps; verify `Ops.Canary`'s checks run `precommit --all`, which holds every step of the product's gate, and Axonn's `fail` line names `graph` (task 3.1).
  {no-behavior: a reading; no step list needs an entry, because `precommit --all` already runs `graph`}

## 4. Every precommit step (added 2026-11-08)

- [ ] 4.1 Find why the canary did not report Axonn's `graph` failures on 2026-11-08, by running the canary and Axonn's `mix precommit --all` at the same commit and diffing the step lists. Verify: the cause, with file and line, is recorded in this change. {no-behavior: a recorded finding} {tier: standard}
- [ ] 4.2 Make `Ops.Canary` run the step list the product's own `precommit --all` prints, not a list kept in the canary. Verify: a fixture product whose only failing step is `graph` is reported with `graph` named; oracle: the canary's step set equals the product's.
