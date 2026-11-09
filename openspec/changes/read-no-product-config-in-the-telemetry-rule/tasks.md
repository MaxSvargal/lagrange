## 1. The catalog without a product

- [x] 1.1 Write `testing/FR-1171/S1` first in `packages/lagrange_observability/test/lagrange/observability/catalog_static_events_test.exs`, red on `main` with "`:product` under `:lagrange_kernel` is not set". Then make `Catalog.events/0` list the hand-written and verification events only, and move the declaration families to `Catalog.derived_events/0`. Verify S1 and the package suite. Oracle: `events/0` calling `entries()` again fails S1.
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/catalog.ex -- `derived_events()` added back into `events/0`
  Caught-by: packages/lagrange_observability/test/lagrange/observability/catalog_static_events_test.exs -- "the platform's events are listed with no product configured"

## 2. Gates

- [x] 2.1 Run the gates. Run `mix precommit --all`, `mix precommit`, `mix openspec.check` and `openspec validate read-no-product-config-in-the-telemetry-rule --strict`. Verify each exits 0 and that `source_rules` under `MIX_ENV=dev` ends with its own verdict. {no-behavior: gate runs; no logic}
