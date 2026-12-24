## 1. Name the step

- [ ] 1.1 Write `coding-loop/FR-2153/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/blocked_step_test.exs` with recorded turns as in `blocked_answer_test.exs`, red on the base, which drops `step`. Then add `step` to `Blocked.read/1`, `Blocked.ask/2`, the `verdict` event and the closing note schema, and the prompt sentence (design D1). Fault-injection plan: append the step outside the parentheses; the `waits_on_task` rule's regex still matches but S1's pinned text fails. Second: append `; step: ` with no value for a note without one; S2 fails. Oracle: reading `step` from the text instead of the object fails S1. {tokens: 25000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/blocked_step_test.exs test/lagrange/loop/blocked_answer_test.exs` green.

## 2. Answer with the standing text

- [ ] 2.1 Write `coding-loop/FR-2154/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/steward_deferred_check_test.exs` with `Lagrange.Loop.Test.StewardCase`, red on the base, which knows no `deferred_check`. Then add the rule and its guards to `AskRules` (design D2), `given_by` to `Policy` and the standing `by` to `Decide.valid/3` (design D3), and an entry to `priv/steward.example.exs`. Fault-injection plan: decide as the orchestrator; S1 fails with "addressed to the person". Second: skip the deny words on the text; S3 answers. Oracle: answering on any `needs_person` ask fails S2. {tokens: 35000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/steward_deferred_check_test.exs test/lagrange/loop/steward_ask_rules_test.exs test/lagrange/loop/steward_policy_test.exs` green.

## 3. Gates

- [ ] 3.1 Run `mix openspec.check` and `openspec validate let-the-steward-defer-a-check-that-needs-another-place --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 6000} {tier: standard}
