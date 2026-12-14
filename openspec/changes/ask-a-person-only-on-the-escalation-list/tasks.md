## 1. The escalation list (`coding-loop/FR-10017`)

- [ ] 1.1 Write `coding-loop/FR-10017/S1` to `S3` as an example table in `packages/lagrange_loop/test/lagrange/loop/escalation_list_test.exs`. Then the kinds, the refusal and the check order in `packages/lagrange_loop/lib/lagrange/loop/blocked.ex`, the resume and gate of a refused note in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` `judge/8`, the kinds in the coder system prompt and the closing note's schema, and the loop branch of `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`. Fault-injection plan: admit `needs_person` (S1 fails); park the second refusal (S2 fails). {tokens: 60000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files: packages/lagrange_loop/test/lagrange/loop/escalation_list_test.exs,packages/lagrange_loop/test/lagrange/loop/blocked_kind_test.exs --wait 3000` green.
- [ ] 1.2 Let the loop run the later tasks of a change whose task parked on an escalation when they do not depend on it (`hold-only-the-tasks-a-dependency-touches`). {after: 1.1} {tokens: 40000} {tier: deep}

## 2. Environment faults (`coding-loop/FR-10018`)

- [ ] 2.1 Write `coding-loop/FR-10018/S1` and `S3` in `packages/lagrange_loop/test/lagrange/loop/watch_orphan_resume_test.exs`. Then the orphan answered in its reap tick and the alert past the limit in `packages/lagrange_loop/lib/lagrange/loop/watch.ex` and `packages/lagrange_loop/lib/lagrange/loop/reap.ex`. Fault-injection plan: read the orphan asks before the reap again (S1 fails); escalate to the person past the limit (S3 fails). {tokens: 40000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files: packages/lagrange_loop/test/lagrange/loop/watch_orphan_resume_test.exs --wait 3000` green.
- [ ] 2.2 Write `coding-loop/FR-10018/S2` in `packages/lagrange_loop/test/bring_a_slots_git_deps_to_its_lock_before_a_turn_test.exs`. Then the `env:` hold, `Blocked.env_limit/0` and the slot-deps hold in `packages/lagrange_loop/lib/lagrange/loop/runner.ex`. Fault-injection plan: park with an ask (S2 fails); alert on the first hold (S2 fails). {tokens: 30000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files: packages/lagrange_loop/test/bring_a_slots_git_deps_to_its_lock_before_a_turn_test.exs --wait 3000` green.
- [ ] 2.3 Turn the gate's machine park past its retries (`coding-loop/FR-1943`) into an `env:` hold with the same alert, keeping the steward rule `harness_fixed` for the parks already open. {after: 2.2} {tokens: 50000} {tier: deep}

## 3. Granted acts (`coding-loop/FR-10019`)

- [ ] 3.1 Write `coding-loop/FR-10019/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/steward_granted_acts_test.exs` with a policy literal. Then the six person-act kinds in `packages/lagrange_loop/lib/lagrange/loop/steward/deny.ex` and a steward action per kind that names the grant on its audit row. {after: read-the-stewards-standing-grants-from-one-table 1.2} {tokens: 60000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files: packages/lagrange_loop/test/lagrange/loop/steward_granted_acts_test.exs --wait 3000` green.

## 4. Questions ahead (`coding-loop/FR-10020`)

- [ ] 4.1 Write `coding-loop/FR-10020/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/questions_ahead_test.exs`. Then the planner's question batch before a change's first task, the `provisional` decision in the closing note's schema and the coder prompt, and the SCR on a differing answer. {tokens: 60000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files: packages/lagrange_loop/test/lagrange/loop/questions_ahead_test.exs --wait 3000` green.

## 5. Decisions and proposals (`coding-loop/FR-10021`)

- [ ] 5.1 Write `coding-loop/FR-10021/S1` in `packages/lagrange_loop/test/lagrange/loop/hand_back_proposals_test.exs`. Then `decisions` and `proposals` in the closing note's schema, the `closed` event fields, and the steward pass that drafts or extends from each proposal in `packages/lagrange_loop/lib/lagrange/loop/steward/drafts.ex`. {after: 4.1} {tokens: 60000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files: packages/lagrange_loop/test/lagrange/loop/hand_back_proposals_test.exs --wait 3000` green.

## 6. The metric (`coding-loop/FR-10022`)

- [ ] 6.1 Write `coding-loop/FR-10022/S1` in `packages/lagrange_loop/test/lagrange/loop/asks_per_50_closed_test.exs`. Then `asks_per_50_closed` and `environment_ask_share` in `metrics --json` and the daily orchestrator alert in the watch. {tokens: 30000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files: packages/lagrange_loop/test/lagrange/loop/asks_per_50_closed_test.exs --wait 3000` green.

## 7. Gates

- [ ] 7.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate ask-a-person-only-on-the-escalation-list --strict` and the precommit gate. Verify each exits 0. {tokens: 10000} {tier: gate}
