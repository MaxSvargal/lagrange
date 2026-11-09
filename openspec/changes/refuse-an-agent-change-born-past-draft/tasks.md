## 1. The check

- [ ] 1.1 Refuse an agent's diff that adds a change born past `draft`. Verify: `Gatehouse.OpenSpec.StatusAgentBornTest` refuses a change born `in-progress` and one born `approved`, passes `draft`, and passes a person or the runner adding `approved`; oracle: red on main.
- [ ] 1.2 Update the `status.agent_approval` fix text. Verify: `refusal_fix_test.exs` passes.

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
