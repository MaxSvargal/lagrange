## 1. The pass (`coding-loop/FR-2057`)

- [x] 1.1 Write `coding-loop/FR-2057/S1` first in `packages/lagrange_loop/test/lagrange/loop/strategist_pass_test.exs` with fixture fleet rows from the injected runner of `Lagrange.Loop.Fleet`, a `strategy_pass` entry 20 minutes old and a base verdict that turns red; red on the base, where `strategist` is no verb. Then add the `strategy_pass` kind to `Lagrange.Loop.Store.LedgerRule`, the base verdict and the newest ledger entry time to the `fleet --here` row, `Lagrange.Loop.Strategist.triggers/2`, and the `strategist wait` and `strategist record` verbs (design D2, D3). Oracle: `strategist wait` returns before its time naming `red_base`; the record written after it names the trigger, the reads and the acts; a record with no `--read` is refused. {tokens: 55000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/strategist_pass_test.exs test/lagrange/loop/fleet_test.exs --max-cases 2` green; S1 red on the base.
  Fault-injection plan: compare triggers with the window start instead of the last pass; S1 must fail with the 20-minute-old pass. Return on the time limit only; S1 must fail on the elapsed time.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/strategist.ex -- (a) `wait/3` compares triggers with the window start (now less 3600 s) instead of the last pass; (b) `poll/1` returns on the time limit only (`_ when elapsed <` for `[] when elapsed <`)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/strategist_pass_test.exs -- (a) S1 red, the first line is `silent beta` after 0 s instead of `red_base alpha` (0/1 passed); (b) S1 red, `red_base alpha` after 3600 s instead of 60 s (0/1 passed)
- [x] 1.2 After 1.1, write `coding-loop/FR-2057/S2` first in `packages/lagrange_loop/test/lagrange/loop/strategist_coach_test.exs` with Lagrange and Axonn fleet rows each holding an open item on the same slow check step, Lagrange's opened first; red on the base. Then add `Strategist.shared/1` and the cause part of `strategist coach` (design D4), sending through `Lagrange.Loop.Direction` with `--tool strategist`. Oracle: two `direction` items, one per orchestrator, both naming Lagrange as owner; a second `coach` sends none. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/strategist_coach_test.exs --max-cases 2` green.
  Fault-injection plan: pick the owner by the newest item; S2 must fail on the owner. Key the direction by product instead of cause; S2 must fail on the second pass.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/strategist.ex -- (a) `shared/1` picks the owner by the newest item (`Enum.max_by`); (b) the `coach` event keyed by product instead of cause
  Caught-by: packages/lagrange_loop/test/lagrange/loop/strategist_coach_test.exs -- (a) S2 red, the direction names axonn as owner (0/1 passed); (b) S2 red, the second coach sends again: two directions in lagrange (0/1 passed)
- [x] 1.3 After 1.1, write `coding-loop/FR-2057/S3` first in `packages/lagrange_loop/test/lagrange/loop/strategist_absent_test.exs`: an operator with no `strategy_pass` entry ever and a stopped strategist, a goal off target for two windows through `Lagrange.Loop.Watch.tick/2`; a guard, green once 1.1 is in, kept for the regression. Assert the `drift:` item is addressed to the orchestrator, is readdressed to the person as `coding-loop/FR-2054` says, and that no item is addressed to or waits on the strategist. {tokens: 15000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/strategist_absent_test.exs test/lagrange/loop/drift_test.exs --max-cases 2` green.
  Fault-injection plan: hold the drift readdress until a `strategy_pass` entry exists; S3 must fail.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/drift.ex -- `readdress/3` holds the drift readdress until a `strategy_pass` entry exists
  Caught-by: packages/lagrange_loop/test/lagrange/loop/strategist_absent_test.exs -- S3 red, `drift:green` stays addressed to the orchestrator after the window past the plan (0/1 passed)

## 2. Coaching (`coding-loop/FR-2058`)

- [x] 2.1 After 1.2, write `coding-loop/FR-2058/S1` first in `packages/lagrange_loop/test/lagrange/loop/strategist_coach_test.exs` with Lagrange and RESHER fleet rows each carrying one reviewer finding of the class "whole suite where one package's suite sufficed", and a temp drafts directory; red on the base. Then add the lesson signatures, finding classes and waste classes to the `fleet --here` row, `Strategist.mistakes/1` and the mistake part of `strategist coach` (design D5), moving the open-or-extend step of `Lagrange.Loop.Waste.draft/4` to one function both call. Oracle: one direction per product whose decision is the `mix lagrange.lessons add` line naming the shape, one draft `encode-SHAPE` with the evidence, and on a second pass in the same ISO week no new direction and no second Evidence line. {tokens: 55000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/strategist_coach_test.exs test/lagrange/loop/waste_draft_test.exs --max-cases 2` green.
  Fault-injection plan: count a shape only within one product; S1 must fail with no direction. Extend the draft on every pass; S1 must fail on the Evidence count.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/strategist.ex -- `mistakes/1` counts a shape only within one product (`any count >= 2` in place of the sum)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/strategist_coach_test.exs -- S1 red, no direction sent (1/2 passed)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/strategist.ex -- the draft's Evidence line written on every pass (`if true`)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/strategist_coach_test.exs -- S1 red, two Evidence lines against one on the second pass (1/2 passed)

## 3. The skills

- [x] 3.1 After 1.2 and 2.1, add `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-strategist/SKILL.md` (the pass of `coding-loop/FR-2057`: the scheduled wake and the background `strategist wait`, the reading order from `fleet`, the forms of a direction and a strategy revision, the reads after a compaction, `strategist coach`, `strategist record`, the weekly rebuild of the operator's priorities file through `Gatehouse.Lessons.scrub/2` and the method question of design D7) and `references/owner-priorities.md` as an empty template (design D6). Add one line to `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md`: a direction signed by an operator's tool is answered as the operator's own, within that operator's grants. {no-behavior: skill text} {tokens: 20000}
  Verify: `mix test ops/test/skill_names_test.exs` and `mix gatehouse.step prompt_names` green.

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate offer-operators-an-optional-strategist --strict`. Verify each exits 0. {tokens: 10000}
