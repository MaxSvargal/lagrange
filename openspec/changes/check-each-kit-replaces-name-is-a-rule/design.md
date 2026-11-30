## Context

`Ops.KitSurface.kit/1` reads the surface rows of `LagrangeTestKit` and each package kit, and, with `read-the-kit-hygiene-rows-from-lagrange-gen`, the rules of the configured rows module. A row's `replaces:` is a list of atoms the README prints.

## Evidence

MEASURED 2026-11-24 on 130.17.17.61, as dev2, on lane/kitfin-1125 (Lagrange main 61469e52a plus that draft's rows): the names of `packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex` rows, 15, against the `replaces:` names of `packages/lagrange_test_kit/lib/lagrange_test_kit.ex` and `packages/*/test_kit/lagrange/test_kit/test.ex`, 23. Names in `replaces:` and no rule: `action_chains`, `ad_hoc_excludes`, `basic_auth_header`, `browser_test`, `hand_attached_query_handler`, `hand_tree`, `hand_written_isolation_tests`, `on_exit_teardown`, `platform_mechanics`, `retry`, `shared_mode`, `skip` (12).

## Decisions

### D1. One more finding in the kit half of `package_surface`

`kit/1` adds a finding per `{entry, name}` whose name is not a rule of the configured rows. With no rows module configured, it adds none, as for the rules check.

### D2. Rename or drop, per name

Task 2.1 decides each of the 12 names: a name another rule covers is renamed to that rule; a name that only describes a practice is dropped from `replaces:`.

## Risks / Trade-offs

- [A row whose every name is dropped has an empty `replaces:`, which the surface test refuses] -> such a row keeps the rule its entry replaces in practice, or the task names the row for a person.
