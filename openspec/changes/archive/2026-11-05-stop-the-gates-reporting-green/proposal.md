## Why

The gates say a thing passed when it did not. Lagrange's ledger holds 58 of 58 canary
rows as `ok`, while the canary's own clone records `openspec.ash.sync` failing five times.
A check that cannot run prints a note and passes. The only thing that runs `mix prepush`
on a push is a local hook at an absolute path. Every other change in this set relies on
these gates, so this one lands first.

## What Changes

- **A step has a real outcome.** `ok`, `warned`, `failed` and `skipped` are distinct in
  the summary and the ledger. A canary failure is `warned`. It still does not fail a push,
  as `testing/FR-295` says, but it no longer reads as `ok`.
- **The ledger stops reusing an answer about another product's state.** The canary's hash
  takes the product's commit, so a rerun cannot report an earlier pass for a changed product.
- **The canary runs everything.** A clean clone has an empty diff, so 31 of its 38 scoped
  steps skip today. The canary passes a full run.
- **A check that could not run fails.** That covers a `boundary.packages` compile failure,
  a missing `openspec` CLI, and a gate that names a path or glob matching nothing.
- **One enforcement that does not live on a laptop.** A GitHub Actions workflow runs
  `mix prepush`. `.gitlab-ci.yml` leaves once its mirror is confirmed dead.
  `mix gatehouse.githooks --check` finds a hook path that points outside the checkout.
  The workflow is deferred: the owner declined GitHub CI on 2026-11-05, and it waits
  on `lane/gates-ci` (design D22, `deferred.md`).
- **A test that commits is not async.** A source rule finds it, and the two known tests
  move to `async: false`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: step outcomes, checks that could not run, remote enforcement, and async rules.

## Impact

- `gatehouse`: `Gatehouse.Gates` (`attempt/2`, the ledger hash), `gatehouse.githooks`.
- `ops/lib/canary.ex`, `ops/lib/gates.ex`, `ops/lib/gates/runs.ex`, `.gatehouse.exs`.
- `gatehouse_openspec`: the validity pass.
- New `.github/workflows/`. `.gitlab-ci.yml` goes. Deferred with the workflow (D22).
- `lagrange_engine` tests `directive_exactly_once_test.exs` and `directive_withdraw_race_test.exs`.
- No product code. A product's ledger format gains two values through its pin.

## Non-Goals

- Making a canary failure block a push. `testing/FR-295` stands.
- Fixing Axonn's `openspec.ash.sync` finding, which `port-the-products-to-the-standard-connection` does.
- Turning report-only passes such as `complexity` into blocking ones. They become visibly
  `warned` when they have findings.
- Finding the reported compile race by theory. Task 5.1 tries to reproduce it, and a real
  reproduction gets its own change.
- Branch protection settings, which are the repository owner's.

## Consumers

- Reelsberry's and Axonn's `mix precommit` output and ledgers.
  Cost: a run that said `ok` may now say `warned` or fail, for example when the `openspec` CLI is absent from a machine.
  Escape hatch: `LAGRANGE_CANARY=0` stays, and now records `skipped`.
