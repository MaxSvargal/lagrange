## 1. Validation

- [ ] 1.1 Add `validate:` to the `caddy.env` and Caddyfile templates. Verify `deployment/FR-291/S1` in `test/edge_validate_test.exs`. Oracle: without either `validate:` S1 fails.
- [ ] 1.2 Converge staging; verify `changed=0` on the second run.

## 2. Gates

- [ ] 2.1 `mix precommit` and `mix openspec.check` green.
