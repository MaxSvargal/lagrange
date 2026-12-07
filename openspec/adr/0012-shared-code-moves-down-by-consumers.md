# ADR 0012: Shared code moves down by consumers

- **Status:** accepted
- **Date:** 2026-10-22
- **Produced by:** `rule-what-products-share`
- **Applies to:** `apps/**`, `packages/**`, `sdk/**`, `ops/layers.exs`, every
  product built on the framework
- **Amended by:** ADR 0013 (decision 1, first use); ADR 0016 (decisions
  1, 2 and 4: a generic part is a capability from its first use).
- **Amends:** ADR 0010 decision 2. The package both products depend on is
  a capability, a layer between the framework and the products.

## Context

ADR 0010 says products never name each other and that a capability a
second product needs "moves to a package both depend on". No layer held
such a package, and nothing failed when one product named another.
Reelsberry is the second product.

## Decision

1. **Code lives at the lowest tier whose consumers need it.**
   - **First use:** the code stays in the product that needs it.
   - **A second product needs it:** it moves to a capability package both
     products depend on. The capability layer sits between the framework
     and the products in `ops/layers.exs`. It names the platform and the
     framework, never a product, and lists the modules products may name
     as public.
   - **Every product needs it:** it moves into the platform core, under
     ADR 0010's rule that every product could use it.
2. **A declaration needs three uses.** A behaviour becomes a declaration,
   a DSL entity a product writes, only at its third use. Two uses stay
   functions.
3. **Products never name each other.** Each product is its own layer. A
   reference from one product to another is a `:sideways` violation
   (`platform/FR-044`). Shared code moves down a tier, never across.
4. **The rule is a decision, the check is at the proposal.** "Two products
   need it" cannot be measured before the second product exists.
   `verification/FR-058`'s Consumers section is the check when a package
   is proposed. The layer check enforces the direction of references
   (`platform/FR-044` to `FR-046`).

## Consequences

- The app builder's hosting stays in the builder until Reelsberry needs
  it. Moving it then is a move to a capability, not a rewrite.
- A capability package is added when its second consumer is named, not
  before.
- The layer violation count has a ceiling that only goes down
  (`platform/FR-046`).
