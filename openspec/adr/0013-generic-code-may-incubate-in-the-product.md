# ADR 0013: Generic code may incubate in the product

- **Status:** proposed
- **Date:** 2026-11-14
- **Produced by:** `let-a-product-incubate-a-generic-package`
- **Amended by:** ADR 0016 (decisions 2 and 3: a part that is clearly
  generic moves to the platform when it is written; incubation is for
  unclear shape).
- **Applies to:** `packages/**`, `ops/layers.exs`, every product that
  keeps a generic mechanism in its own repository
- **Amends:** ADR 0012 decision 1, "First use: the code stays in the
  product". Decisions 2 and 3 of ADR 0012 stand.

## Context

ADR 0012 keeps code in the product until a second product needs it,
then moves it to a capability package. For a generic mechanism, such as
documents, registers or numbering, the first product's names reach into
the code while it waits, and the move becomes a rewrite. The owner
decided on 2026-11-14: generic mechanisms are written as separate
packages from the first day, product-agnostic, English, with their own
tests and messages through gettext (the product ships its translations),
living in the product repository marked incubating, and moving to
Lagrange when a second product needs them, without a rewrite.

## Decision

1. **At first use, product-agnostic code may be an incubating package.**
   For an engine it should be. An incubating package:
   - is its own Mix project under `packages/`, with its own tests and a
     conformance kit that any second implementation or consumer can run;
   - names no module of its product (`platform/FR-255`), and takes
     product behaviour through configuration or callbacks the product
     passes in;
   - writes its text in English and shows every user-facing message
     through gettext; the product ships the translations;
   - is marked in the product's `ops/layers.exs` under `incubating:`.
2. **It stays in the product tier.** Its files are the product's, in
   the product's layer, until a second consumer needs it. The product
   names its public modules like any package's.
3. **At the second consumer it moves to a capability package
   unchanged.** The move edits `ops/layers.exs`, not the code. The
   capability layer and its rules (ADR 0012 decision 1, second bullet)
   are as before.
4. **Unchanged from ADR 0012:** a declaration needs three uses
   (decision 2), and products never name each other (decision 3).
5. **What a check holds:** the directory is a Mix project with tests,
   and no file of it names a product module. English text, gettext and
   the conformance kit are conventions, unenforced.

## Consequences

- A product pays a package boundary at first use and saves the rewrite
  at the second. Code that is not generic stays in the product, as
  ADR 0012 says.
- Lagrange's `capability` layer stays empty until a second product names
  a consumer; an incubating package is not a capability.
- An incubating package that never gets a second consumer remains
  product code with a stricter boundary.
