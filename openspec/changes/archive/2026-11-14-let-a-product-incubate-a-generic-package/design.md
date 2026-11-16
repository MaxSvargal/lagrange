## Context

ADR 0012 decision 1 keeps first-use code in the product and moves it to
a capability when a second product needs it. For ordinary code that is
right. For an engine whose whole value is that it is generic, the move
is where the cost sits: the first product's names have by then leaked
into it. `Gatehouse.Graph.Layers` already gives a file an owner
`{layer, key}` and `kind/4` already reports `:sideways` between two
keys of one keyed layer. Nothing says "inside one product, this part
must not name the rest".

## Goals / Non-Goals

Goals: the owner's rule becomes an ADR; the one thing a check can hold,
that an incubating package names no product module, is held; the move to
a capability is a declaration edit. Non-goals are in the proposal.

## Decided

- **The owner's decision of 2026-11-14 is the ADR's decision.** Quoted
  in the proposal. Reason: it is the owner's.
- **The ADR amends decision 1 only.** Decisions 2 and 3 of ADR 0012
  are kept as written, as the owner's instruction names them.

## Decisions

### D1. The mark is a key of `ops/layers.exs`, not a new layer

`incubating: %{"packages/NAME" => PRODUCT_KEY}` beside `layers:`. The
package's files stay in the product tier through the product's own rows
(a missing row is reported), so `kind/4` and FR-025's `:private` rule
apply as to any product file. Alternative: a fifth layer between
framework and product. Rejected: a layer is a tier of reference
direction, and an incubating package sits in the product tier exactly
until it moves; a layer would make the move a re-tiering of every
reference.

### D2. One new violation kind, `:incubating`

`Layers.kind/4` returns `:sideways` between two keys. Inside one key it
gains: `from` owned by an incubating directory and `to` owned by the
same product outside every incubating directory gives `:incubating`.
Between two incubating directories of one product nothing is reported
when `to` is public. Alternative: list the incubating package as its own
key of `product:`. Rejected: `:sideways` would then also forbid the
product from naming the package, which is the use it exists for.

### D3. The Mix project check is two file tests

A listed directory needs `mix.exs` and a `test` directory. English text,
gettext and a conformance kit are not checkable without reading prose,
so the ADR states them as conventions. Alternative: require
`priv/gettext`. Rejected: a package with no user-facing message would
carry an empty directory to satisfy a check.

### D4. The move needs no rewrite because the check already held it

Because D2 holds the package free of product names from its first
commit, the move is the declaration edit of `platform/FR-255/S4`. A
package's `mix.exs` cannot name the product app either: the product
module it would reach is the module D2 reports.

### D5. The ADR number

0013 is the next free number on `origin/main` and on every local and
remote branch seen on 2026-11-14.

## Deferred

- `mix lagrange.gen.extension --incubating PRODUCT`: scaffold the
  package with the gettext directory, a conformance-kit stub and the
  `incubating:` row. Build it with the first incubating package, when
  the shape is known (second use of the scaffold).
- A check that an incubating package has no user-facing string outside
  gettext. Build it when a case slips through.

## Risks

- A product mixes product-specific policy into an incubating package
  through a callback argument or configuration. D2 sees module names,
  not meaning; review sees the rest. Mitigation: the ADR names
  configuration, not code, as the channel for product behaviour.
