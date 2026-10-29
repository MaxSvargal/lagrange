## 1. Kernel and extensions

- [ ] 1.1 Create `lagrange_billing` from billing and `lagrange_payments`, and move the payments providers out of `product/dsl.ex` into billing's DSL contribution. Verify: billing suites pass; `gatehouse.api` shows only moved rows.
- [ ] 1.2 Create `lagrange_storage` from storage and assets. Verify: storage and assets suites pass; `gatehouse.api` shows only moved rows.
- [ ] 1.3 Rename the rest to `lagrange_kernel`, move `Platform.Application` and `Platform.Ports.*` into it, and keep `lagrange_platform` as a dependency-only package. Verify: axonn and Reelsberry compile unchanged against the pin.
  - Decided 2026-10-29: 1.1, 1.2 and 1.3 land in one record. The compatibility `lagrange_platform` depends on billing and storage, and they depend on the kernel, so extracting either before the rename leaves a cycle or drops billing from products. Kernel code that names billing or storage today: `platform_config.ex` `jobs/0` (read the extensions through `Lagrange.Extension.get/3` on runtime atoms), `platform_supervisor.ex` (the storage workspace registry and supervisor move to `Lagrange.Storage.Extension.children/1`), `product/dsl.ex` (a doc string only), `mix lagrange.billing.seed_plans` (moves with billing), and `config/config.exs` (`Tenant` `period_platform_tokens`, lifecycle participants). `Lagrange.Platform.Application` names `Lagrange.Engine.Kernel` and `Lagrange.ModelAccess.Extension`, and engine depends on platform, so the moved module refers to both as runtime atoms.

## 2. Merges

- [x] 2.1 Merge `lagrange_ai` and `lagrange_media` into `lagrange_model_access`, and `lagrange_fonts` into `lagrange_site`. Verify: each merged suite passes; `gatehouse.api` shows only moved rows.
  - Decided 2026-10-29: `lagrange_media` merges into `lagrange_model_access` and its package is deleted: no product lists it. `lagrange_fonts` merges into `lagrange_site`; `lagrange_fonts` stays as a dependency-only package until 2026-12-31 because axonn lists it.
  - Decided 2026-10-29: `lagrange_ai` and `lagrange_payments` stay separate packages. A generated application installs each one itself (`priv/items/{chat,assistant}`, `mix igniter.install lagrange_payments`). Merging them would make every generated application depend on model access or billing, and through those on the kernel, Ash and Postgres. `lagrange_billing` depends on `lagrange_payments` instead of absorbing it.
  - Decided 2026-10-29: `gatehouse.api` treats a dropped row that another package's `api.snapshot` now holds as moved (design, "Enforcement").

## 3. Config and first run

- [ ] 3.1 Moved modules read their own app's config keys, then `:lagrange_platform`, logging one warning per old-app key. Verify: a billing rates test with the key set under each app.
- [ ] 3.2 A fresh database migrates from empty through every registered package's `migrations_path/0`. Verify: first-run test compares `pg_dump --schema-only` with the dump taken before the split; oracle: an empty diff.
