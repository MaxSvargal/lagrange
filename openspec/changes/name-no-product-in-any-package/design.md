## Context

`old_names` already scans every tracked line for `axonn`, with a
baseline of 162 rows and kept reasons. Axonn's D2 asks for a rule over
`packages/*/lib` with four words and a baseline that only shrinks.
`keep-the-core-compact` D3 widens the word list to `studio` in any case
and product routes, and scans `lib`, `config` and `priv`.

Reuse record: `Gatehouse.SourceRules` and its `rule/2`, the
`old_names` row format and kept reasons, `mix fix` for baseline
removals. New: the word list key and one rule module.

## Decisions

### D1 One rule for packages, `old_names` for the rest

`product_names` owns `packages/`; `old_names` keeps the rest of the tree
and drops its package rows into the new baseline. Alternative: widen
`old_names`' regex (rejected: its 162 rows mix `apps/`, docs and
package rows, and the package rows need their own shrink-only check).

### D2 Words are word-bounded, case as listed

Each list entry is a regex source; `axonn` and `studio` are listed with
`(?i)`, `Conversation` and `Variant` as written, so `conversation_id`
in a generic chat module is not caught while `Studio` and `studio_*`
are.

### D3 A new row needs a kept reason

A row without `persisted:`, `generated-app contract:` or `window:`
fails, so the baseline grows only for names that cannot move without
breaking stored data or deployed apps.

## Risks

- `Variant` and `Conversation` are ordinary words; a false finding is a
  rewording or a kept row.

## Open questions

None. The word list follows `keep-the-core-compact` D3, which is
decided.
