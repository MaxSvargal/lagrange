## 1. Brief

- [x] 1.1 Write `coding-loop/FR-1982/S1` first in the prompt test; red on the base. Then replace the affected instruction in `prompt.ex`, `role_prompt.ex` and `turn-waits.rules` with the focused `mix test`. Verify S1. Oracle: restoring the old line fails S1. Verify line: `coding-loop/FR-1982/S1` pass in `packages/lagrange_loop/test/lagrange/loop/coder_brief_checks_test.exs`. {after: none} {tokens: 60000}
- [x] 1.2 After 1.1, write `coding-loop/FR-1983/S1` first; red on the base. Then add the rules list from the closed tasks' first-check findings. Verify S1. Verify line: `coding-loop/FR-1983/S1` pass in `packages/lagrange_loop/test/lagrange/loop/coder_brief_checks_test.exs`. {after: 1.1} {tokens: 60000}

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate leave-the-affected-run-to-the-gate --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {after: 1.2} {tokens: 10000}
