## Why

A number a product computes from rows (a balance, a total, a count of
open items) has no way back to the rows. Ash aggregates and calculations
return the value only. The framework explains one kind of value today:
where a resolved configuration value came from
(`Lagrange.Engine.Profiles.Explain`, `agents/FR-277`), a layered lookup and
not a fold of rows. `Lagrange.Resource.Feed` folds a live set of rows
without a read and keeps no link from the fold to its rows. Nothing else
in the packages names provenance, lineage or drill-down.

An accounting product (RESHER) needs the way back everywhere a person
reads a number: a stock balance on a card, a debt in a list, a cell of a
report (its report engine, change 23, requires "drill a cell down to its
documents"), the figure in an invariant's refusal message. Each is
written by hand today, with the rule that the rows must add up to the
number kept by discipline.

A person who cannot see why a number is what it is either distrusts it
or asks support. Showing the rows is the cheapest support there is.

## What Changes

- **An `explain` declaration for a computed value.** An aggregate is
  explained without code: its source rows are the rows of its path read
  with its filter. A calculation names a module that returns the Ash
  query of its source rows.
- **The explanation is an Ash query.** The caller reads it with its own
  actor and tenant, and loads the attributes it shows, such as who wrote
  a row, when, and through which document.
- **The rows are read as the reader reads.** Rows the reader may not read
  are counted and not shown, and none of their values is returned.
- **A derived test that the rows add up.** For each explained value, the
  test kit checks that the fold of the source rows, read by an actor who
  may read them all, equals the value.

## Non-Goals

- Explaining a value computed outside Ash (a value held in a column with
  no fold behind it). A product explains those itself.
- A report engine, a report drill-down page or any page. The platform
  returns rows; a product draws them.
- Explaining a value as of a past time. The rows answer for the value as
  it is read now; a product with history chooses the query for a date.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-131` (an explained value returns the
  query of its source rows) and `platform/FR-111` (hidden rows are
  counted, never shown).
- `testing`: adds `testing/FR-1014` (the rows add up to the value).

## Impact

`lagrange_resource` gains one DSL section naming the explained
aggregates and calculations, one function that returns the source query,
and one hidden-row count. The test kit gains one law, which sits beside
the transitions kit in `lagrange_resource`'s `test_kit/`
(`ship-conformance-kits-with-dsl-packages`). Nothing changes for
a value nobody explains.

## Consumers

one (incubating)

RESHER is the consumer: register balances and totals (its changes 17 and
18) and the report engine's cell drill-down (its change 23). A second
consumer in the platform is plausible (a billing renewal charge's overage
line, `billing/FR-004`) but nobody has asked for it.

Cost: one section, one query function, one count, one law.
Escape hatch: a product writes its own query for the rows behind a number, as today.
