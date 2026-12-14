## 1. The refusal (`coding-loop/FR-10011`)

- [x] 1.1 Write `coding-loop/FR-10011/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/carried_test.exs` with a temporary repository and a bare `origin`; red on the base, which has no reader. Then add `Gatehouse.OpenSpec.Carried` by design D1 and D2 and call it from `mix gatehouse.lane.new --change` and `mix lagrange.loop run`. {tokens: 30000}
  Verify: `lagrange-lane-run lagrange files:packages/gatehouse_openspec/test/gatehouse/open_spec/carried_test.exs --wait 7000` green.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/carried.ex:105 -- dropped the open-task filter of a landed commit
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/carried_test.exs:90 -- "another change's hand-back, a landed branch and a spec-only commit carry nothing" (a landed commit was named)

## 2. The listing (`coding-loop/FR-10012`)

- [x] 2.1 Write `coding-loop/FR-10012/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/handbacks_test.exs`; red on the base. Then add `Lagrange.Loop.Handbacks` (lines, JSON and the watch step of design D3 and D4), its status lines and its call in the watch tick. {tokens: 25000}
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/handbacks_test.exs --wait 7000` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/handbacks.ex:41 -- a hand-back alerted at any age
  Caught-by: packages/lagrange_loop/test/lagrange/loop/handbacks_test.exs:55 -- "a hand-back older than 30 minutes alerts until main holds it" (an item opened for `lane/new-1`)

## 3. The skill (`coding-loop/FR-10013`)

- [x] 3.1 Write `coding-loop/FR-10013/S1` first in `packages/gatehouse_openspec/test/claude_plugin_test.exs`; red on the base. Then rewrite "Delivery and effect" and add "Hotfixes" in the `lagrange-orchestrator` skill. {tokens: 10000}
  Verify: `lagrange-lane-run lagrange files:packages/gatehouse_openspec/test/claude_plugin_test.exs --wait 7000` green.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md:175 -- dropped the landed commits and `git log --grep` from the "Before any new fix lane" line
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_test.exs:272 -- "it lands before it re-briefs and waits on no heavy check" (no `git log --grep`)
