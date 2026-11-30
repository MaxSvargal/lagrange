## Context

`plan/2` checks `skip:` by resource before planning any action; `plan/3` plans one action.

## Evidence

MEASURED 2026-11-24 on 130.17.17.61, as dev2, on lane/kitfin-1125 (Lagrange main 61469e52a plus `fail-a-read-that-hides-its-own-tenants-row`): `List.keyfind(skip, resource, 0)` at `packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex:298` is the only reading of `skip:` in `assert_isolated/2`; `plan/3` (`packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex:311`) takes no skip.

## Decisions

### D1. The action entry is read in `plan/3`

`plan/3` returns `{:skipped, resource, reason}` for an action whose `{resource, action.name}` key `skip:` names, before generating input. The resource entry stays in `plan/2`.

- Rejected: a separate `skip_actions:` option. One option with two key forms is what `skip:` readers expect.

## Risks / Trade-offs

- [A product skips every action one by one, which reads as proven] -> a run whose every action is skipped still fails as a proof over nothing (`testing/FR-296/S4`).
