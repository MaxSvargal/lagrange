## Context

Read on `fe6b72b18`. `tenant_content` (`Lagrange.Resource`) takes `key`,
`from`, `removed_with`, `kept`, `unowned_rows`, `export` and
`export_reason`; `Lagrange.Resource.Verifiers.TenantContent` refuses a
declaration the resource cannot honour and an `export false` without a
reason. `Lagrange.Tenancy.Content.resources/0` lists every declared resource
of the configured domains; `order/1` drops the `kept` ones and sorts the
rest leaf-first. `Lagrange.Tenancy.Purge.steps/0` caches that order, and
`Lagrange.Tenancy.Export` builds its archive from the same steps. The
kernel's `content_declared_test.exs` holds every table keyed by an
organization to a step, a removed-with child, a `kept/0` entry or the
unowned list.

After `derive-row-security-from-tenant-isolation`, the row policy comes from
attribute multitenancy as well as from the `tenant_content` key, and
`Lagrange.Platform.RowLevelSecurity.tables/0` walks the domains. So the
policy no longer needs `tenant_content`, and declaring it is left with one
meaning: the platform offboards these rows.

RESHER declares attribute multitenancy on `tenant_id` and
`isolated?(:by_check)` on every company resource through `Resher.Resource`,
and no `tenant_content`.

## Goals / Non-Goals

**Goals:** one requirement says what declaring tenant content commits a
product to; a product can keep a declared resource out of the platform's
offboarding, explicitly and with a reason; a product's suite can prove it
decided for every tenant resource; every scenario of `tenancy/FR-016` is
keyed.

**Non-Goals:** running the product's own removal or export; RESHER's other
entry gaps (proposal, Non-Goals).

## Decisions

### D1. A third treatment, `offboarding :product`, beside removal and `kept`

`tenant_content` gains `offboarding` (`:platform | :product`, default
`:platform`) and `offboarding_reason` (a non-blank string). The verifier
refuses `:product` without a reason, and `:product` with `kept`,
`removed_with`, `export` or `export_reason`, naming the resource and the
options (`tenancy/FR-035/S3`, `S4`). `key`, `from` and `unowned_rows` keep
their meaning, so the resource keeps its derived policy, its parent fill
and its non-null rule.

- Alternative: no declaration at all for content the product offboards.
  Rejected: an undeclared tenant table is then indistinguishable from a
  forgotten one, and `tenancy/FR-036` could not tell them apart.
- Alternative: `kept` with the reason "the product removes it". Rejected:
  `kept` means the platform keeps the rows past the organization; a product
  that removes them would make the kernel's own table check lie.
- Alternative: `export false` plus `kept`. Rejected for the same reason, and
  it takes two options to say one thing.

### D2. The removal's steps leave a product-offboarded resource out

`Content.order/1` drops a product-offboarded entry as it drops a `kept`
one, so `Purge.steps/0` and the export leave it out with no change of
their own (`tenancy/FR-035/S2`). `Content.product_offboarded/0` returns
`%{table => reason}` beside `kept/0`, and `content_declared_test.exs`
accepts a table in it. `Content.resources/0` still lists the resource, so
the `from` fill and the key's non-null check apply. A removed resource
whose `removed_with` parent is product-offboarded fails `order/1`, as one
whose parent is kept does today.

### D3. The assertion runs in the product's suite, at run time

`LagrangeTestKit.TenantContent.assert_declared(domains \\ Lagrange.Config.ash_domains())`
walks the domains' resources with the `Lagrange.Resource` extension and
fails, listing each offender, when a resource has an attribute named
`tenant_id`, `owner_ref` or `tenant_ref`, or declares
`multitenancy strategy: :attribute`, and declares no `tenant_content`
(`tenancy/FR-036/S1`); and when a resource declares `offboarding :product`
while no module of `Lagrange.Tenancy.Lifecycle.participants/0` exports
`purge/1` (`tenancy/FR-036/S2`). It reads the kernel at run time, as the
test kit does elsewhere, so `lagrange_test_kit` gains no compile-time
dependency.

- Alternative: a compile-time verifier in `Lagrange.Resource`. Rejected: it
  would fail every product on attribute multitenancy the day this lands,
  and the lifecycle participants are not known at compile time.
- Alternative: a `mix` task. Rejected: the product's suite already runs on
  every commit, and the kernel's own rule is a test today.

### D4. Keys for the existing rule

`tenancy/FR-016/S1`, `S3` and `S5` are what the three subject-tagged tests
of `content_declared_test.exs` prove; they take the scenario keys, with S1
also reading the declared key's `allow_nil?`. `tenancy/FR-033/S1` takes its
key on the existing test of `tenant_content_test.exs`. `S2` and `S4` have no
test: a new engine test records a transcript event without an organization,
and removes organization A's run children beside B's.

## Enforcement

`tenancy/FR-035/S1` and `S2` in
`packages/lagrange_kernel/test/lagrange/tenancy/content_offboarding_test.exs`;
`S3` and `S4` in
`packages/lagrange_resource/test/lagrange/resource/tenant_content_offboarding_test.exs`;
`tenancy/FR-036/S1` to `S3` in
`packages/lagrange_test_kit/test/lagrange_test_kit/tenant_content_test.exs`;
`tenancy/FR-016/S1`, `S3`, `S5` in
`packages/lagrange_kernel/test/lagrange/tenancy/content_declared_test.exs`;
`S2`, `S4` in
`packages/lagrange_engine/test/lagrange/engine/tenants/run_content_test.exs`;
`tenancy/FR-033/S1` in
`packages/lagrange_resource/test/lagrange/resource/tenant_content_test.exs`.

## Risks / Trade-offs

- [A product declares `offboarding :product` and never removes the rows] ->
  `tenancy/FR-036/S2` checks that a participant with `purge/1` exists, not
  that it removes this resource. The product's own offboarding test proves
  that; the usage rules say so.
- [`Purge.steps/0` is cached in `:persistent_term`] -> the new filter sits
  in `order/1`, before the cache, so the cache holds the filtered steps.
- [A product turns the assertion on with hundreds of undeclared resources]
  -> the failure lists them all at once, and `TenantOwned` or a product
  macro (RESHER's `Resher.Resource`) can declare the section for all of them.

## Migration Plan

No product change and no migration. RESHER declares `tenant_content` per
company resource in its change 151 and calls the assertion. Rollback:
revert; no platform resource uses the option.

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `tenant_content` `kept` | Rejected as the product's treatment (D1): it means the platform keeps the rows. |
| `Lagrange.Tenancy.Content.order/1` | Extended: drops product-offboarded entries as it drops kept ones. |
| `Lagrange.Resource.Verifiers.TenantContent` | Extended: two clauses. |
| `content_declared_test.exs` (kernel) | Reused as the platform's half of `tenancy/FR-016`; the test kit assertion is its product half. |
| `LagrangeTestKit.TenantIsolation` | Read for shape; it checks isolation, not the offboarding declaration, so a separate module. |
| `Lagrange.Tenancy.Lifecycle.participants/0` | Reused as is by the assertion. |
| RESHER's triage in change 151, task 1.4 | Replaced for RESHER by the assertion. |
