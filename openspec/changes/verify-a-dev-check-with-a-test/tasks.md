## 1. The rule (target: 0 asks parked for a missing dev server, dev database, `.env` or browser)

- [ ] 1.1 Write `coding-loop/FR-1551/S1` first in `packages/lagrange_loop/test/lagrange/loop/coder_prompt_test.exs`; it is red on the base. Then add the sentence of design D1 to the opening paragraph of `prompt.ex`, regenerate `test/fixtures/loop/prompts/coder_system.txt`, and add it to "Stop and escalate" in `lagrange-lane-protocol`. Verify S1 and `coding-loop/FR-777/S1`, `S2`. Oracle: the sentence in the prompt only fails S1's protocol half. {tokens: 30000} {tier: standard}
- [ ] 1.2 Write `coding-loop/FR-1551/S2` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/blocked_check_test.exs`, with a scripted coder; both are red on the base. Then add rule 2b of design D2 to the check of `coding-loop/FR-780`. Verify S2, S3 and `coding-loop/FR-780/S1` to `S4`. Oracle: a check that resumes on every `missing_machine` note fails S3. {tokens: 40000} {tier: standard}

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate verify-a-dev-check-with-a-test --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
