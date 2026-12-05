## 1. The declaration

- [x] 1.1 Write `tenancy/FR-037/S1` and `tenancy/FR-037/S2` first in `packages/lagrange_resource/test/lagrange/resource/record_reference_test.exs` over probe resources; red while no section exists. Then add the `record_reference` section with `reference` and `kind_reference` entities, the `Lagrange.Resource.Reference.Registry` behaviour and a transformer that adds the attributes (`id_type:` uuid or string) and the index over `(tenant, type, id)`. Verify S1, S2 and that a resource with no section is unchanged. {tokens: 50000}
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/transformers/record_reference.ex -- add `<role>_kind` for a `reference` entity too
  Caught-by: packages/lagrange_resource/test/lagrange/resource/record_reference_test.exs -- a `reference :owner` resource holds no `owner_kind`

## 2. The kind check

- [x] 2.1 Write `tenancy/FR-038/S1` and `tenancy/FR-038/S2` first in `packages/lagrange_resource/test/lagrange/resource/record_reference_kind_test.exs`; red while any kind is accepted. Then add the validation on create and on a change of the kind, putting the error on the kind attribute. Verify S1, S2. {tokens: 30000}
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/validations/known_kind.ex -- accept the kind when the registry lists any kind
  Caught-by: packages/lagrange_resource/test/lagrange/resource/record_reference_kind_test.exs -- `invoice` is refused when the registry lists `customer`

## 3. The resolver

- [x] 3.1 Write `tenancy/FR-039/S1` and `tenancy/FR-039/S2` first in `packages/lagrange_resource/test/lagrange/resource/record_reference_resolve_test.exs`; red while no resolver exists. Then add `Lagrange.Resource.Reference.resolve/3` over `Ash.get/3` with `actor:` and `tenant:`, mapping every failure to `{:error, :not_found}` and logging the cause without the id. Verify S1, S2. {tokens: 40000}
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/reference.ex -- return `{:error, :forbidden}` when the actor may not read the target
  Caught-by: packages/lagrange_resource/test/lagrange/resource/record_reference_resolve_test.exs -- the four refusals return one result

## 4. Gates

- [x] 4.1 Run `mix precommit` and `openspec validate add-a-tenant-scoped-record-reference --strict`; run `mix gatehouse.openspec.check`. {tokens: 15000}
  Fault-injection: openspec/changes/add-a-tenant-scoped-record-reference/tasks.md -- none, a gate-run task changes no behavior
  Caught-by: openspec/changes/add-a-tenant-scoped-record-reference/tasks.md -- not applicable, the gates it names are the check
