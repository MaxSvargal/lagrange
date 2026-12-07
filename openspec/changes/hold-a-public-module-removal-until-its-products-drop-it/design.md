## Context

See proposal.md, "Why". Reuse record: the removed set and the product read
of `refuse-removing-a-module-a-product-still-names` (D1, D2),
`Gatehouse.Estate` repo rows (`packages/gatehouse/lib/gatehouse/estate.ex`),
`Gatehouse.OpenSpec.Land.hold/3` and `unhold/2`, `Lagrange.Loop.Inbox.open/2`.
New: the rename half of the set, the item, the hold's lift and `waive`.

## Decisions

### D1 The set includes a rename

A module the head's snapshot lacks and a changed `defmodule` line renames
is removed under its old name; the item names the new one. A name an
upgrader's declared rename covers is left out.

### D2 The product's main, not a checkout

The check asks the estate for the product's repo row and reads the
product's `main` at the mirror the row names, as the removal's author sees
it. It reads sources only, as `testing/FR-1043` does; it builds nothing.

### D3 One item per module and product

Key `removal:<module>:<product>`, so a second run opens nothing, and the
item is closed by the check when the name is gone.

### D4 The hold rides the land queue

`Land.hold(root, branch, {:text, "removal:<module>:<product>"})` while the
item is open; `unhold/2` when it closes. A removal pushed outside the
queue is the push refusal's case.

### D5 The waiver is a decision recorded in the change

`mix lagrange.loop waive KEY --reason TEXT` appends the reason to the
removing change's `tasks.md` the same turn (the operator's answer is
recorded, never asked twice), closes the item and lifts the hold.

## Enforcement

`gates/FR-1588` and `gates/FR-1589`, in the canary step of prepush and the
land queue's tick.

## Risks / Trade-offs

A removal waits on a product it may not concern when the read is wrong; the waiver is the way out.

## Forward review

### Related changes

`mix gatehouse.openspec.related` hits: `refuse-removing-a-module-a-product-still-names` (extended in effect, depends on it), `raise-a-consumers-pin-after-a-green-platform-main` (follows it), `list-a-products-domain-crossings-at-its-pin-bump` (no overlap).

### Options

Two-way door: the item, the hold and the waiver are files and queue rows, removable by deleting the check.

### Load and time budget

One source read per product per removal range, as `refuse-removing-a-module-a-product-still-names`; the ranges that touch no snapshot skip it. Baseline of that read is not yet measured.

### Complexity

O(files of a product) per removed module.

### Resource bounds

No process of its own; a product mirror fetch per run, bounded by the canary's fetch.

### Recursion and re-entry

The check runs on a tick; a re-run opens nothing (key) and lifts the hold when the name is gone.

### Failure and degraded mode

An unreadable product is printed as unchecked and holds nothing; the push refusal still applies.

### Security and tenancy

Reads sources of a product mirror the canary already reads; `n/a:` no tenant data.

### Public interface

`mix lagrange.loop waive KEY --reason TEXT` is new; the inbox item key is a new contract.

### Observability

The held branch count and the open `removal:` items in `mix lagrange.loop status`.

### Second and third step

Rename detection can feed the upgraders' declared renames; at 10x products the read is one per product in parallel.
