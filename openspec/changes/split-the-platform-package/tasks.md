## 1. Kernel and extensions

- [ ] 1.1 Create `lagrange_billing` from billing and `lagrange_payments`, and move the payments providers out of `product/dsl.ex` into billing's DSL contribution. Verify: billing suites pass; `gatehouse.api` shows only moved rows.
- [ ] 1.2 Create `lagrange_storage` from storage and assets. Verify: storage and assets suites pass; `gatehouse.api` shows only moved rows.
- [ ] 1.3 Rename the rest to `lagrange_kernel`, move `Platform.Application` and `Platform.Ports.*` into it, and keep `lagrange_platform` as a dependency-only package. Verify: axonn and Reelsberry compile unchanged against the pin.

## 2. Merges

- [ ] 2.1 Merge `lagrange_ai` and `lagrange_media` into `lagrange_model_access`, and `lagrange_fonts` into `lagrange_site`. Verify: each merged suite passes; `gatehouse.api` shows only moved rows.

## 3. Config and first run

- [ ] 3.1 Moved modules read their own app's config keys, then `:lagrange_platform`, logging one warning per old-app key. Verify: a billing rates test with the key set under each app.
- [ ] 3.2 A fresh database migrates from empty through every registered package's `migrations_path/0`. Verify: first-run test compares `pg_dump --schema-only` with the dump taken before the split; oracle: an empty diff.
