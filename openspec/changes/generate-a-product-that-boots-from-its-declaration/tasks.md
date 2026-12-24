## 1. Tenant resource in one line

- [ ] 1.1 Write `packages/lagrange_resource/test/lagrange/resource/tenant_test.exs` first for `tenancy/FR-034/S1` and `S2`. Verify red on the missing module. {tier: standard}
- [ ] 1.2 Write `Lagrange.Resource.Tenant` by D2. Verify 1.1. Oracle: omitting `TenantOwned` from the expansion compiles and fails S1's isolation read.

## 2. Processes and wiring

- [ ] 2.1 Write `packages/lagrange_kernel/test/lagrange/platform/children_test.exs` for `platform/FR-148/S1` to `S3` first. Verify red: the counter is not started. {tier: standard}
- [ ] 2.2 Return four children from the web kit, admin kit and model access extensions, and the feed from the extension of `lagrange_engine_admin`, by D3. Verify 2.1 and `mix test` in the four packages.
- [ ] 2.3 Write `test/lagrange/platform/wiring_once_test.exs` for `platform/FR-149/S1` and `S2` first. Verify red on the `product:` fetch. {tier: standard}
- [ ] 2.4 Make the child options optional, derive domains, add the `queues` DSL section, and remove `same_product!/1`, with upgrade steps that drop the child options and the `oban_config/2` call. Verify 2.3 and the upgrader test on a Reelsberry copy.

## 3. Framework migrations

- [ ] 3.1 Write `test/lagrange/platform/repo/framework_migrations_test.exs` for `platform/FR-150/S1` and `S2` first. Verify red. {tier: standard}
- [ ] 3.2 Add the framework migration path by D5, with the refusal of a contraction before its expanding release, and move the kernel's own schema migrations into it. Verify 3.1 and a clean `mix ecto.reset` in Reelsberry.

## 4. Generator

- [ ] 4.1 Write `packages/lagrange_gen/test/mix/tasks/lagrange_new_test.exs` for `platform/FR-147/S1` and `S2` first, tagged heavy. Verify red. {tier: standard}
- [ ] 4.2 Write `mix lagrange.new` by D1, with `{:lagrange_devtools, ..., only: :dev}` in the generated `mix.exs` and the engine with its admin pages only under `--agents`. Verify 4.1, record the line count and the wall time from `new` to green as `MEASURED`.

## 5. Products and gates

- [ ] 5.1 Run the upgrader on Reelsberry and Axonn and record the before and after counts of the Metric section as `MEASURED`. Verify `mix prepush` in each.
- [ ] 5.2 Run `mix precommit`, `mix openspec.check` and `openspec validate generate-a-product-that-boots-from-its-declaration --strict`.
