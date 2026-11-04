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
`fold(rows) :: term()`; the derived test of `testing/FR-943` keeps them
honest. Alternative: tracking every row read during a calculation
(rejected: costly on every read and blind to rows filtered in SQL).

### D2. Provenance is declared on the source, once

`author`, `time` and `origin` belong to the row's resource, not to each
value that sums it. A posting product already stores all three on each
movement; the declaration names them. Alternative: a platform-wide audit
table joined in (rejected: a second write per row, and it duplicates
`ash_events` where a product uses it).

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

## Reuse record

- Ash aggregates (`Ash.Resource.Aggregate`): path and filter reused to
  build the source query.
- `Lagrange.Engine.Profiles.Explain`: examined; explains configuration
  layers, not rows. Its single wording shared by page and task is the
  model for an explanation's text.
- `Lagrange.Resource.Feed`: examined; folds rows live and keeps no link
  back, not reused.
- `ash_events` and `Lagrange.Accounts.Event`: examined as provenance
  sources; a product may point `origin` at an event, nothing added.
- `ash_paper_trail`: examined; versions of one row, not the rows behind
  a value.

## Risks / Trade-offs

- [A large explanation] → the source query is an Ash query and pages with
  keyset pagination like any read.
- [The count of hidden rows leaks their existence] → see Open Questions;
  the count never carries values.

## Open Questions

- May a product turn off the hidden-row count where even existence is
  sensitive (personal data)?
- Should an explanation of a value at a past date be part of this change
  for ledgers with a time dimension, or stay a product query?
