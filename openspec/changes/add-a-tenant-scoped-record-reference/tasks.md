## 1. The declaration

- [ ] 1.1 Write `tenancy/FR-037/S1` and `tenancy/FR-037/S2` first in `packages/lagrange_resource/test/lagrange/resource/record_reference_test.exs` over probe resources; red while no section exists. Then add the `record_reference` section with `reference` and `kind_reference` entities, the `Lagrange.Resource.Reference.Registry` behaviour and a transformer that adds the attributes (`id_type:` uuid or string) and the index over `(tenant, type, id)`. Verify S1, S2 and that a resource with no section is unchanged. {tokens: 50000}
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/transformers/record_reference.ex -- add `<role>_kind` for a `reference` entity too
  Caught-by: packages/lagrange_resource/test/lagrange/resource/record_reference_test.exs -- a `reference :owner` resource holds no `owner_kind`

## 2. The kind check

- [ ] 2.1 Write `tenancy/FR-038/S1` and `tenancy/FR-038/S2` first in `packages/lagrange_resource/test/lagrange/resource/record_reference_kind_test.exs`; red while any kind is accepted. Then add the validation on create and on a change of the kind, putting the error on the kind attribute. Verify S1, S2. {tokens: 30000}
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/validations/known_kind.ex -- accept the kind when the registry lists any kind
  Caught-by: packages/lagrange_resource/test/lagrange/resource/record_reference_kind_test.exs -- `invoice` is refused when the registry lists `customer`

## 3. The resolver

- [ ] 3.1.1 Write `tenancy/FR-039/S1` first in `packages/lagrange_resource/test/lagrange/resource/record_reference_resolve_test.exs`; red while no resolver exists. Then add `Lagrange.Resource.Reference.resolve/3`, looking the kind up in the registry and reading the target with `Ash.get/3` with `actor:` and `tenant:`, returning `{:ok, record}`. Verify S1. {tokens: 15000}
- [ ] 3.1.2 After 3.1.1, write `tenancy/FR-039/S2` first in the same file; red while a refusal returns anything but `{:error, :not_found}`. Then map every failure of `resolve/3` (another tenant, a target the actor may not read, a deleted target, a kind in no registry) to `{:error, :not_found}` and log the cause with the kind and the tenant, without the id. Verify S1 and S2. {tokens: 25000}
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/reference.ex -- return `{:error, :forbidden}` when the actor may not read the target
  Caught-by: packages/lagrange_resource/test/lagrange/resource/record_reference_resolve_test.exs -- the four refusals return one result

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate add-a-tenant-scoped-record-reference --strict`; run `mix gatehouse.openspec.check`. {tokens: 15000}
