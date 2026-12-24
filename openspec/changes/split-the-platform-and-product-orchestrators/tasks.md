## 1. The log

- [ ] 1.1 Add the `repo` column to the decision log writer and reader, treating a missing value as `lagrange`. Verify: a test reads an old file and a new row and gets both.

## 2. The roles

- [ ] 2.1 Add the two role sections to the orchestrator skill, chosen from the checkout's repo. Verify: the plugin test finds both sections and the role-by-repo rule.
- [ ] 2.2 Refuse a product orchestrator's write to the Lagrange checkout from the skill's own gate. Verify: a fixture session that tries to commit to Lagrange `main` is refused.

## 3. The hand-off

- [ ] 3.1 Add `mix lagrange.loop handoff --products` that passes only when the platform's loops are green, and prints what blocks it. Verify: a stub loop with one red item fails and names it; an all-green stub passes.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate split-the-platform-and-product-orchestrators --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
