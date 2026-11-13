## Why

ADR 0012 decision 1 says: "First use: the code stays in the product
that needs it." For a generic mechanism, a documents engine, a register
engine or numbering, that sentence puts product-agnostic code into
product modules. When a second product arrives, the code must be
untangled from the first product's names before it can move, which is a
rewrite, and nothing until then stops the product's names from leaking
into it.

The owner decided on 2026-11-14 (chat, translated from Russian):
"Agreed" to this proposal: "Generic mechanisms are written as separate
packages from the first day: product-agnostic, English, own tests,
messages through gettext (the product ships its translations). They
live in the product repository marked incubating, and move to Lagrange
when a second product needs them, without a rewrite."

## What Changes

- **A new ADR, 0013**, amends ADR 0012 decision 1. At first use,
  product-agnostic code MAY be an incubating package inside the product
  repository, and for an engine (documents, registers, numbering) it
  SHOULD be. It has its own Mix project, names no product module,
  carries English text with gettext, and has its own tests and
  conformance kit. It stays in the product tier until a second consumer
  needs it, then moves to a capability package unchanged. Decisions 2
  (a declaration at the third use) and 3 (products never name each
  other) stand.
- **`platform/FR-255`**: the layer declaration MAY mark a product's
  package as incubating. The layer check treats it as that product's
  tier, reports a reference from it to any module of its product as an
  `:incubating` violation, and refuses a row whose directory is not a
  Mix project with tests. Moving it to a capability changes the
  declaration only.

## Non-Goals

- Moving any existing code. RESHER decides which of its engines start
  as incubating packages; this change gives it the rule and the check.
- A scaffold flag on `mix lagrange.gen.extension`. Deferred (design,
  Deferred).
- Enforcing English text, gettext use or a conformance kit. They are
  conventions in the ADR, unenforced, like the rest of
  `docs/agents/conventions.md`.
- Changing the capability layer, `platform/FR-044` to `FR-046`, or the
  third-use rule for declarations.

## Assumptions

- The product keeps its own `ops/layers.exs` in its repository, as
  RESHER does; the incubating mark is a key of that file.
- A product-agnostic package that names a second incubating package of
  the same product is allowed when it names a public module; the
  engines build on one another.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-255`.

## Impact

- `packages/gatehouse` (`Gatehouse.Graph.Layers`) and the `layers` gate
  read the new `incubating:` key of `ops/layers.exs`; the header comment
  of `ops/layers.exs` documents it.
- `openspec/adr/0013-*.md` is new; ADR 0012 gains an "Amended by" line.
- `docs/agents/conventions.md` gains one line on incubating packages.
