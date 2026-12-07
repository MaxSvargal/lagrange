## Context

The Axonn change decides the split (its D1) and the cuts (its D2). This
change is the Lagrange side: delete what moved, delegate to it, and
keep callers compiling.

Reuse record: the package is the moved code itself; `defdelegate` for
aliases; `@deprecated` for the compile warning; the test kit's existing
clock freeze for the fake's offset.

## Decisions

### D1 Aliases by `defdelegate`, one module per moved public module

Each `LagrangePayments.X` becomes a module of `defdelegate` lines to
`PaymentProviders.X` with `@deprecated "Use PaymentProviders.X; removed
after <date>"`. A behaviour (`Provider`) is aliased by a module whose
`@callback`s are the package's, so `@behaviour LagrangePayments.Provider`
still compiles. Alternative: `alias` in callers only (rejected: Axonn
and generated code would break at the same commit).

### D2 The window is one stable tag cycle

The window ends at the second stable tag after this change lands, the
date written into each `@deprecated`. This matches the pin cycle
products already follow (`pin-products-to-a-stable-release-tag`).

### D3 The dependency source

The package lives in Lagrange's tree at `packages/payment_providers`,
beside `order_core` and `visitor_sign_in`, and is published only when a
tenant application is exported. `mix.exs` takes it as
`{:payment_providers, path: "../payment_providers"}`, with no
environment override. Lagrange's Hex-only rule does not apply to its
own packages, only to the Axonn library.

### D4 Test-kit hooks stay in Lagrange

The package reads only its own config. `LagrangeTestKit` sets the
package's application environment for a test and keeps the fake
provider's movable clock, as the package's D2 describes.

## Risks

- A provider fix lands in the package before Lagrange bumps it; the
  weekly lock refresh (`refresh-each-lock-within-its-requirements-weekly`)
  picks it up.

## Open questions

1. **The package's name and home.** Options: (a) `payment_providers` on
   Hex under the owner's organization; (b) a `lagrange_`-prefixed name.
   Recommendation: (a), as the Axonn change recommends. Owners of
   generated applications see a neutral library they can keep after an
   export. This change uses whatever name that change settles.
   Settled 2026-12-07: `payment_providers`, at home in `packages/` (D3).
