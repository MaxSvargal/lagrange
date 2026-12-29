## 1. The role

- [x] 1.1 Add `roles/host_context` with the shared defaults and delete each copy; add the dependency to each reading role. Verify `deployment/FR-286/S1` and `deployment/FR-287/S1` in `test/host_context_test.exs`. Oracle: re-adding `lagrange_product` to `drift`'s defaults fails S1; deleting `drift`'s dependency fails S2.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/drift/defaults/main.yml -- added `lagrange_product: x`
  Caught-by: packages/lagrange_host/test/host_context_test.exs -- "no variable is defaulted in two roles"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/drift/meta/main.yml -- deleted the file
  Caught-by: packages/lagrange_host/test/host_context_test.exs -- "a role reading a host fact lists host_context among its dependencies"
- [x] 1.2 Regenerate a product's site and converge staging; verify `changed=0` on the second run. {no-behavior: moved to verify-finished-changes-on-their-hosts}

- [x] 1.3 Write `packages/lagrange_host/usage-rules/hosts.md`, linked from `CLAUDE.md`: the manifest, the generated playbook, the host facts, converging, drift, Molecule. {no-behavior: agent doc}

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} `mix precommit`, the `lagrange_host` suite and `mix openspec.check` green.
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
  Moved: the suites, the `affected` step and the prepush of this task run once for all, in task 49.1 of `verify-finished-changes-on-their-hosts`.
