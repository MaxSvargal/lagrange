## 1. The strategy record (`coding-loop/FR-2044`)

- [x] 1.1 Write `coding-loop/FR-2044/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/strategy_test.exs`, driving `Mix.Tasks.Lagrange.Loop.run/1` in a temp repository with revision files for two operators; both red on the base, where the ledger has no `strategy` kind. Then add the kind to `Lagrange.Loop.Store.LedgerRule`, `Lagrange.Loop.Strategy` with the read and checks of design D2 and the conflict item of D3, the `strategy set|show` verbs in `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` and `Lagrange.Loop.Commands`, and the `--tool`/`--operator` fields of D1 on the write. Oracle: the revision's goal with metric, target and date in `strategy show`; both operators' revisions kept; one `strategy_conflict:PRODUCT` person item naming both priorities; a refused revision with no cited figure. {tokens: 55000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/strategy_test.exs test/lagrange/loop/orchestrator_test.exs --max-cases 2` green; S1 and S2 red on the base.
  Fault-injection plan: key revisions by operator alone so the second overwrites the first; S2 must fail on the kept revisions. Compare all of `priority` instead of its first entry; S2 must still pass and a third case with equal first entries must fail with a conflict item.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/strategy.ex -- revisions keyed strategy:OPERATOR alone, so a second revision overwrites the first
  Caught-by: packages/lagrange_loop/test/lagrange/loop/strategy_test.exs -- S1, S2 and the equal-first case red (0/3), S2 on the kept keys
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/strategy.ex -- conflict compares the whole priority list instead of its first entry
  Caught-by: packages/lagrange_loop/test/lagrange/loop/strategy_test.exs -- equal first entries are no conflict red with a conflict item; S1 and S2 stay green (2/3)

## 2. Directions (`coding-loop/FR-2045`, `coding-loop/FR-2043`)

- [x] 2.1 After 1.1, write `coding-loop/FR-2045/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/direction_test.exs` over the test store with a fixed `:now`, calling `Lagrange.Loop.HealthPass.findings/1` for S1 and `direction close` for S2; both red on the base, where `direction` is no verb. Then add `Lagrange.Loop.Direction` and the `direction send|close|refuse|revert|list` verbs (design D5), and the unanswered-direction finder of D7 in `HealthPass`. Oracle: a health finding naming the direction and the RESHER orchestrator at 70 minutes and none at 50; the `direction_closed` event holding the median and the runs read; a `close` without `--read` refused. {tokens: 55000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/direction_test.exs test/lagrange/loop/health_pass_test.exs --max-cases 2` green.
  Fault-injection plan: count the open time from the last revision instead of the opening; S1 must fail. Accept a close with no `--read`; S2 must fail.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- the direction finder ages an item from its last decision (none, so now) instead of its opening
  Caught-by: packages/lagrange_loop/test/lagrange/loop/direction_test.exs -- S1 red: no finding at 70 minutes (2/3)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/direction.ex -- close accepted with --evidence and no --read
  Caught-by: packages/lagrange_loop/test/lagrange/loop/direction_test.exs -- S2 red: the close without --read raised nothing (2/3)
- [x] 2.2 After 2.1, write `coding-loop/FR-2043/S2` first in `packages/lagrange_loop/test/lagrange/loop/operator_tool_test.exs` with a policy file granting nothing for production and a direction `--act deploy:production --tool strategist`; red on the base. Then add `Direction.admit/2` over `Lagrange.Loop.Steward.Deny` and `Lagrange.Loop.Steward.Policy` (design D6). Oracle: the direction item refused with reason `no grant`, one person item `direction_ungranted:ID` carrying the strategist's recommendation, and no deploy event or staging record written. {tokens: 35000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/operator_tool_test.exs --max-cases 2` green.
  Fault-injection plan: check only the policy and skip `Steward.Deny`; S2 must fail with a policy entry that names production. Address the ungranted item to the orchestrator; S2 must fail on the addressee.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/direction.ex -- admit skips Steward.Deny and checks only the policy, whose entry names production
  Caught-by: packages/lagrange_loop/test/lagrange/loop/operator_tool_test.exs -- S2 red: the deploy direction was admitted, no refusal line (0/1)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/direction.ex -- direction_ungranted item addressed to the orchestrator
  Caught-by: packages/lagrange_loop/test/lagrange/loop/operator_tool_test.exs -- S2 red on the addressee (0/1)

## 3. Drift (`coding-loop/FR-2046`, `coding-loop/FR-2043`)

- [x] 3.1 After 1.1, write `coding-loop/FR-2046/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/drift_test.exs`, calling `Lagrange.Loop.Watch.tick/2` at window closes with 6 started or runnable fixture changes, 3 of them with a metric line naming a goal, and a goal whose `source` is an injected reader; both red on the base. Then add `Lagrange.Loop.Drift` (design D8), its call on the vitals clock of `coding-loop/FR-2039`, the figures in the `vitals` entry and in `Lagrange.Loop.Digest`, the `drift:` item, and its readdress to the person after a window that follows the orchestrator's last `plan` write. Oracle: the digest's unlinked share of 1/2, one `drift:unlinked` item, the person item naming the goal and the figure on the third window, and no `hold:` written. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/drift_test.exs test/lagrange/loop/vitals_test.exs test/lagrange/loop/digest_test.exs --max-cases 2` green.
  Fault-injection plan: count a change with no metric line as linked; S1 must fail on the share. Readdress on the first open window instead of after the plan write; S2 must fail. Count an `unmeasured` goal as off target; a third case with a failing reader must fail.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/drift.ex -- (a) every change counted as linked (`unlinked = []`); (b) readdress guard reduced to `true` (no plan write, no window after it); (c) an unreadable goal given outcome `off` instead of `unmeasured`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/drift_test.exs -- (a) S1 red on the share, "0" vs "1/2" (2/3 passed); (b) S1 and S2 red, item addressed to the person on the first window (1/3 passed); (c) the unmeasured case red (2/3 passed)
- [x] 3.2 After 3.1, write `coding-loop/FR-2043/S1` first in `packages/lagrange_loop/test/lagrange/loop/operator_tool_test.exs`: an operator with no tool and runnable changes, one window close; a guard, green on the base once 3.1 is in, kept for the regression. Assert the `vitals` entry, the drift figures and the digest exist and no item names a tool. {tokens: 15000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/operator_tool_test.exs --max-cases 2` green.
  Fault-injection plan: skip the drift pass when no `strategy` entry names a tool; S1 must fail on the missing figures.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/vitals.ex -- the drift pass run only when some `strategy` entry names a tool
  Caught-by: packages/lagrange_loop/test/lagrange/loop/operator_tool_test.exs -- FR-2043/S1 red on the missing drift figures, `entry.data["drift"]["changes"]` nil vs 2 (1/2 passed)

## 4. The fleet read (`coding-loop/FR-2047`)

- [x] 4.1 After 3.1, write `coding-loop/FR-2047/S1` first in `packages/lagrange_loop/test/lagrange/loop/fleet_test.exs` with a fixture fleet file (two loop hosts, four products) and an injected runner that answers for one host with `fleet --here --json` rows built from fixture repositories and fails for the other; red on the base, where `fleet` is no verb. Then add `Lagrange.Loop.Fleet` and the `fleet [--operator NAME] [--here] [--json]` verb of design D9, with the `loop: [fleet: [checkouts:]]` setting in `Lagrange.Loop.Config`. Oracle: exit 0, two full rows, two rows naming the unreachable host and its error, and a `missing` field for a source with no record. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/fleet_test.exs --max-cases 2` green.
  Fault-injection plan: raise on the first host error; S1 must fail on the exit. Give one row per unreachable host instead of one per product; S1 must fail on the row count.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/fleet.ex -- (a) a host error raised instead of turned into a row; (b) the rows deduplicated to one per unreachable host
  Caught-by: packages/lagrange_loop/test/lagrange/loop/fleet_test.exs -- (a) S1 red, the RuntimeError of the refused host ends the read (0/1 passed); (b) S1 red on the row list, three rows instead of four (0/1 passed)

## 5. The scorecard (`coding-loop/FR-2048`)

- [x] 5.1 After 2.1, write `coding-loop/FR-2048/S1` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/metrics/predictions_test.exs` from seeded `prediction_scored` events (10 by `tool:strategist`, 6 held, 1 reverted); red on the base. Then add `Gatehouse.OpenSpec.Metrics.Predictions` and its rows in `mix gatehouse.metrics`, and in `packages/lagrange_loop` the prediction fields of directions and bets and the due scoring through the `Lagrange.Loop.EffectCheck` reader (design D10), covered by a case in `packages/lagrange_loop/test/lagrange/loop/direction_test.exs`. Oracle: the strategist's row at 60% with one reverted direction; one scored event per prediction across two ticks. {tokens: 50000}
  Verify: `cd packages/gatehouse_openspec && MIX_ENV=test nice -n 10 mix test test/gatehouse/open_spec/metrics/predictions_test.exs test/gatehouse/open_spec/metrics_test.exs --max-cases 2` and `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/direction_test.exs --max-cases 2` green.
  Fault-injection plan: count `unmeasured` as missed; S1 must fail with a seeded unmeasured event. Score a prediction on every tick after its due time; the direction case must fail with two events.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/predictions.ex -- unmeasured counted among the measured predictions
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metrics/predictions_test.exs -- S1 red, share 0.545 vs 0.6 with the seeded unmeasured event (0/1 passed)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/predictions.ex -- the already-scored check dropped, so every tick after the due time scores again
  Caught-by: packages/lagrange_loop/test/lagrange/loop/direction_test.exs -- the prediction case red, two prediction_scored events across the two ticks

## 6. The orchestrator skill

- [x] 6.1 After 2.2, 3.1 and 4.1, edit `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md` (whose window the orchestrator is; record an operator's goal with `strategy set`; answer a `direction` by `close` with evidence or `refuse` with a reason; act on a `drift` item by correcting the plan first, asking second, holding only under a grant; read `fleet` for questions across products) and `references/operator.md`. {no-behavior: skill text} {tokens: 15000}
  Verify: `mix test ops/test/skill_names_test.exs` passed (6). `mix gatehouse.step prompt_names` red only on the base finding `references/lane-brief.md:9` (`mix gatehouse.lane.start`, present at `int/strat-1205`); none of the names this task adds.

## 7. Gates

- [x] 7.1 {no-behavior: gate runs; no logic} Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-each-operators-strategy-and-catch-drift --strict`. Verify each exits 0. {tokens: 10000}
  Verify: `mix precommit` green on base int/strat-1205 (tree e12936a719a4). `openspec validate keep-each-operators-strategy-and-catch-drift --strict` valid. `mix gatehouse.openspec.ids`: 0 collisions. `mix openspec.check` red on two steps: status.check on the approvals the int/strat-1205 base carries against main (base finding), and citations: `fleet.ex:12`, `:37`, `:71` in the approved read-a-host-inventory-once-per-command now match two files, since task 4.1 adds `packages/lagrange_loop/lib/lagrange/loop/fleet.ex`; that change's proposal and design need the longer path `lagrange_host/fleet.ex`, an edit this lane may not make.
