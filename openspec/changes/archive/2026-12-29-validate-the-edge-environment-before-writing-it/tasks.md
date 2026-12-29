## 1. Validation

- [x] 1.1 Add `validate:` to the `caddy.env` and Caddyfile templates. Verify `deployment/FR-291/S1` in `test/edge_validate_test.exs`. Oracle: without either `validate:` S1 fails.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/tasks/caddy.yml -- the `validate:` line was deleted
  Caught-by: packages/lagrange_host/test/edge_validate_test.exs -- "the edge environment and the Caddyfile are validated as candidates"
- [x] 1.2 Converge staging; verify `changed=0` on the second run. {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} `mix precommit` and `mix openspec.check` green.
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
