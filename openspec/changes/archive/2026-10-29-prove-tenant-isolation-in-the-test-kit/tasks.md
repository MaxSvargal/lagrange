## 1. Isolation test

- [x] 1.1 `LagrangeTestKit.TenantIsolation.assert_isolated/2` over a product's domains. Verify: tests keyed `testing/FR-296/S1`, `S2`; oracle: the leaking fixture resource and action are named.
  - Decided 2026-10-29: the helper reads the declaration with `Spark.Dsl.Extension.get_opt(resource, [:tenant_isolation], :isolated?, nil)`, so the kit takes no dependency on lagrange_resource (which already depends on the kit for its tests); the kit's own suite uses a stand-in Spark extension with the same section.
  - Decided 2026-10-29: an action counts as checked only when it reaches a fresh tenant A row run for tenant A; one that errors or misses its own row is skipped by name, so an error never passes as isolation. Each run seeds its own row.
  - Bug fix 2026-10-29: seeding a resource whose create input could not be generated crashed in `seed/3`, which passed the generator's string reason to `Exception.message/1`. A string reason now passes through as the skip reason; `KitTest.Ungenerable` beside `KitTest.Unseedable` covers both shapes in the test keyed `testing/FR-296/S2`.
  - Decided 2026-10-29: `tenants:`, `scope:` and `skip:` options cover products whose tenant is a foreign key or whose actions need an actor; the default scope is `[tenant: t, context: %{tenant_id: t}]`.
  - Decided 2026-10-29: rows are not wrapped in one sandbox transaction per resource; the caller's DataCase sandbox already rolls the test back.
  - Decided 2026-10-29: `picosat_elixir` is a test-only dependency of the kit, for the policy authorizer in the kit's fixtures.
- [x] 1.2 Usage rules and CHANGELOG Unreleased. Verify: `mix precommit` passes. {no-behavior: docs}
  - Decided 2026-10-29: the kit had no CHANGELOG; this adds one with the Unreleased entry. The surface row uses practice `lowest-layer`, replacing nothing.
