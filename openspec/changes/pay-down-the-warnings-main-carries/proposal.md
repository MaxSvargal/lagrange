## Why

Two report-only steps warn on every `precommit` run on `main`, whatever
the diff touches, and no open change pays them.

- **`complexity`.** MEASURED 2026-11-06 with `mix gatehouse.step
  complexity` on `main` merged into `lane/debt-specs`: 40 measures over
  their rows in 17 packages. `gatehouse` alone holds five: 12 modules
  over 400 lines against 9, 15 functions over 40 lines against 10, 4
  moduledocs over 15 lines against 2, 4 config keys against 2 and 9
  environment variables against 2. Five packages have no
  `complexity.ceiling` at all (`lagrange_billing`, `lagrange_hosting`,
  `lagrange_loop`, `lagrange_storage` and `live_optimistic`), so every
  module they hold is "over no row"; `lagrange_site`'s rows read 0.
  The catch ledger shows `complexity` warned on 564 of 1,649 precommit
  runs from 2026-10-28 to 11-05 (`budget-the-ratchets-with-headroom`
  design, "Cost today").
- **`rule_tests`.** The step reports 10 test files that "enforce a
  declaration rule from outside" and are not in
  `ops/baselines/rule_tests.tsv`: 643 warned runs in the ledger. Several
  look like tests of a source tool (`boundary_adopt_test.exs`,
  `templates_test.exs`), which the detector's regexes (`Code.string_to_quoted`
  with `Path.wildcard(`) cannot tell from a rule test.

`budget-the-ratchets-with-headroom` (approved) changes how these counts
are judged: a violation count warns only for a new hit in a file the
diff touches. It does not pay the counts that are over today, and once
it lands they stop being visible on unrelated diffs. This change pays
them first.

## What Changes

- Every package gets a `complexity.ceiling`; the five missing ones are
  written at their measure, as limits, in one commit naming each.
- `gatehouse` is brought under its rows by splitting its largest
  modules and functions; the other 11 packages over a row are brought
  under or, where the measure is a design limit chosen on purpose, the
  row is raised through `verification/FR-1093`'s recorded decision, by a
  person.
- Each of the 10 `rule_tests` files is triaged: its rule moves into the
  DSL's verifier (`testing/FR-084`), the detector stops matching a tool's
  own test, or the file gets a baseline row by a person's decision.

## Non-Goals

- Changing the complexity measures or porting them to Credo; that is
  `run-fewer-quieter-gates-within-a-budget` task 3.2.
- Changing how a count is judged; that is
  `budget-the-ratchets-with-headroom`.

## Impact

- `gatehouse`: module splits in `Gatehouse.PackageSurface`,
  `Gatehouse.Tests.Lanes`, `Gatehouse.Tests.SuiteChecks`,
  `Gatehouse.Tests.Closure`, `Gatehouse.Gates`, `Gatehouse.Bookkeeping`
  and others named in the design; possibly `Gatehouse.Tests.RuleTests`.
- Every package under `packages/`: `complexity.ceiling`.
- `ops/baselines/rule_tests.tsv`.

## Consumers

- Axonn, Reelsberry, RESHER: none; their own ceilings are untouched.
