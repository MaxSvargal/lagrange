## Context

See proposal.md, Why. Ash aggregates carry their path and filter as data,
so the rows behind them are knowable; calculations do not.

## Goals / Non-Goals

Goal: any number a person reads can answer "which rows?" with the reader's
own access, and the answer adds up. Non-goals: see the proposal.

## Decisions

### D1. Derive for aggregates, declare for calculations

An aggregate's source query is built from its relationship path and
filter, so it cannot drift. A calculation names a module with two
functions, `source(record, context) :: Ash.Query.t()` and
`fold(rows) :: term()`; the derived test of `testing/FR-1014` keeps them
honest. Alternative: tracking every row read during a calculation
(rejected: costly on every read and blind to rows filtered in SQL).

### D2. The explanation is a query; the caller picks what it shows

The function returns the `Ash.Query` of the source rows and reads
nothing. The caller reads it with `Ash.read/2` and its own actor and
tenant, loads the author, time and document it wants to show, and pages
it like any read. A posting product already stores all three on each
movement, so a declaration naming them adds nothing a `load` does not.
Alternatives: a `provenance` section on the source resource with
verifiers (cut, see Deferred), or a platform-wide audit table joined in
(rejected: a second write per row, and it duplicates `ash_events` where a
product uses it).

### D3. Hidden rows are a count

Leaving hidden rows out silently makes the rows not add up and invites
the reader to distrust the number; showing their values breaks the
policy. A count is the least that keeps both. The count itself is
information (that some rows exist); whether a product may suppress it is
an open question.

### D4. Incubating

One consumer. The code lands where the owner decides once the incubating
period ends; until then RESHER builds the same shape behind its own
module and this change records the contract it will move down to.

### D5. `explain` is an entity of its own section (grounded 2026-11-05)

The proposal says "an option on aggregates and calculations". Spark cannot
add an option to an entity another extension owns, and Ash's `aggregate`
and `calculate` entities take a fixed schema. So the extension adds an
`explanations` section whose `explain` entity names the aggregate or
calculation. The spec's "SHALL be able to declare `explain`" holds;
only the place of the word changes.

### D6. The source query, from the aggregate's own data

In Ash 3.37 an aggregate carries `relationship_path`, `filter` and
`join_filters`, and defaults to `authorize?: true`. The source query starts
at the last resource of the path, filters to rows reachable from the record
through the path with each join filter applied at its hop, and applies the
aggregate's `filter`, through the aggregate's `read_action` when it names
one. An aggregate with `related?: false` (declared with `resource:`, an
unrelated aggregate) has a filter that refers to `parent`; this change
refuses `explain` on it at compile time rather than rebuild that
reference, and a product explains it through a calculation module.

The requirement's sentence that changing an aggregate's filter without its
source query fails the test cannot happen for an aggregate under D1: the
query is built from the filter. Only a calculation can drift, which is
what `testing/FR-1014/S1` observes. No wording is changed.

### D7. Hidden rows against the value the reader sees

The hidden count is the source query counted with `authorize?: false`
inside the actor's tenant, minus the rows the actor's read returns. With
the aggregate's default `authorize?: true`, the value the restricted actor
reads already leaves the hidden rows out, so the visible rows add up to it
and the count says there are more. With `authorize?: false` the value
includes them and the count explains the gap. Both reads run in one
transaction where the data layer has one, so a concurrent write does not
skew the count.

### D8. Where the tests sit while incubating

`verification/FR-058` forbids naming a package's `lib` path in this
proposal or its tasks while Consumers reads `one (incubating)`. The
contract names the package the code is planned for (`lagrange_resource`,
per the proposal's Impact) and its tests by their `test/` path only; task
1.1 is the gate that ends incubation before any code lands. The kit sits
beside the transitions kit in `lagrange_resource`'s `test_kit/`, where
`ship-conformance-kits-with-dsl-packages` moves that kit
(`testing/FR-1012`).

Not grounded on 2026-11-05: RESHER's own explain module, which D4 says
comes first, does not exist yet.

## Reuse record

- Ash aggregates (`Ash.Resource.Aggregate`): path and filter reused to
  build the source query.
- `Lagrange.Engine.Profiles.Explain`: examined; explains configuration
  layers, not rows. Its single wording shared by page and task is the
  model for an explanation's text.
- `Lagrange.Resource.Feed`: examined; folds rows live and keeps no link
  back, not reused.
- `ash_events` and `Lagrange.Accounts.Event`: examined as provenance
  sources; a product may load an event through the query, nothing added.
- `ash_paper_trail`: not a dependency of any package (absent from
  `mix.lock`); by its documentation it versions one row, not the rows
  behind a value. Not added.

## Risks / Trade-offs

- [A large explanation] → the source query is an Ash query and pages with
  keyset pagination like any read.
- [The count of hidden rows leaks their existence] → see Open Questions;
  the count never carries values.

## Deferred

Cut by the owner's simplification review (2026-11-05).

- **The `provenance` section and its two verifiers.** Was
  `platform/FR-110` (`S1`: each row carries author, time and origin;
  `S2`: an `explain` over a source declaring none does not compile) and
  its task. Reason: the explanation is an Ash query (D2), so the caller
  loads those attributes itself. Build the section when a platform page
  draws explanations for resources it does not know, and so needs to be
  told which attributes are the author, the time and the origin.

## Open Questions

- May a product turn off the hidden-row count where even existence is
  sensitive (personal data)?
- Should an explanation of a value at a past date be part of this change
  for ledgers with a time dimension, or stay a product query?
