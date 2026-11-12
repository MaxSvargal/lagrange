## 1. Validation

- [x] 1.1 Add `validate:` to the `caddy.env` and Caddyfile templates. Verify `deployment/FR-291/S1` in `test/edge_validate_test.exs`. Oracle: without either `validate:` S1 fails.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/tasks/caddy.yml -- the `validate:` line was deleted
  Caught-by: packages/lagrange_host/test/edge_validate_test.exs -- "the edge environment and the Caddyfile are validated as candidates"
- [ ] 1.2 Converge staging; verify `changed=0` on the second run.
  {no-behavior: a recorded run on a real host; the logic is graded by 1.1} {tokens: 15000}

## 2. Gates

- [ ] 2.1 `mix precommit` and `mix openspec.check` green.
  {no-behavior: gate runs; no logic} {tokens: 10000}
