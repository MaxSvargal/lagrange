## ADDED Requirements

### Requirement: `testing/FR-1300` - the canary builds only the products its host declares

When `LAGRANGE_CANARY_PRODUCTS` is set, `Ops.Canary` SHALL build, fetch, read for removed packages and stamp only the git products whose name it lists, and every in-repo (`path:`) product. A git product it does not list SHALL cost no fetch and SHALL print one line, `canary: <product>: not on this host; checked by <where>`, where `<where>` is the product's `elsewhere:` text in `ops/canary.exs`, else `elsewhere`. That line SHALL NOT make the step `warned` or `skipped`. Without the variable, every product is built as before. A `blocking: true` product the host does not list SHALL fail the step, since a check that blocks fails when it cannot reach its verdict (`testing/FR-924`).

#### Scenario: a product the host does not declare is named and never fetched {#testing/FR-1300/S1}
- **GIVEN** `ops/canary.exs` names `axonn` with `elsewhere: "the operator's prepush canary and the product's own pin bump"` and `LAGRANGE_CANARY_PRODUCTS=reelsberry`
- **WHEN** the canary runs
- **THEN** it prints `canary: axonn: not on this host; checked by the operator's prepush canary and the product's own pin bump`, makes no git call for `axonn`, and the output holds no fetch error

#### Scenario: an expected absence leaves the step green {#testing/FR-1300/S2}
- **GIVEN** every declared product builds and one product is not declared
- **WHEN** `report/2` runs
- **THEN** it returns `:ok`

#### Scenario: in-repo products need no declaration {#testing/FR-1300/S3}
- **GIVEN** `LAGRANGE_CANARY_PRODUCTS` lists only a git product
- **WHEN** the canary runs
- **THEN** the `path:` product is built as well

#### Scenario: no variable, nothing changes {#testing/FR-1300/S4}
- **GIVEN** `LAGRANGE_CANARY_PRODUCTS` is unset
- **WHEN** the canary runs
- **THEN** every product is built and no `not on this host` line is printed

#### Scenario: a blocking product the host does not list fails {#testing/FR-1300/S5}
- **GIVEN** a `blocking: true` product the host's list leaves out
- **WHEN** `report/2` runs
- **THEN** it returns `{:error, _}` naming the product, and the removed-package check and the stamp read only the products built here

### Requirement: `testing/FR-1301` - a declared product that cannot be fetched warns

On a host that sets `LAGRANGE_CANARY_PRODUCTS`, a listed git product whose fetch fails SHALL make the step `warned`, never `skipped`, and its line SHALL name the source tried, the tail of git's output and the fact that the host declares the product. A listed name that `ops/canary.exs` does not hold SHALL warn naming it. Without the variable, an unfetched product stays `skipped` (`testing/FR-923`), and a blocking product stays `{:error, _}`.

#### Scenario: a declared product with no mirror warns {#testing/FR-1301/S1}
- **GIVEN** `LAGRANGE_CANARY_PRODUCTS=reelsberry` and a source that cannot be fetched
- **WHEN** the canary runs
- **THEN** `report/2` returns `{:warned, _}` whose text names `reelsberry`, its source and `declared on this host`, and the ledger row says `warned`

#### Scenario: a declared name that the file lacks warns {#testing/FR-1301/S2}
- **GIVEN** `LAGRANGE_CANARY_PRODUCTS=resher` and no `resher` in `ops/canary.exs`
- **WHEN** the canary runs
- **THEN** it warns `resher is declared on this host and is not in ops/canary.exs`, and the other products build

#### Scenario: an undeclaring host keeps the skip {#testing/FR-1301/S3}
- **GIVEN** `LAGRANGE_CANARY_PRODUCTS` is unset and a product cannot be fetched
- **WHEN** `report/2` runs
- **THEN** it returns `{:skipped, _}` as before
