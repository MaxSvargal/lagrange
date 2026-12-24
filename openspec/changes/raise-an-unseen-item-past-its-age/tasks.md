## 1. The escalation pass

- [ ] 1.1 Write `coding-loop/FR-573/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/escalate_items_test.exs`, with `on_wait` pointed at a script that appends its input to a file and `LAGRANGE_REACT_ALERT` set through `Lagrange.Env`; both are red on the base, where nothing is sent after the item opens. Then add the pass of design D1 to D4 to `Lagrange.Loop.Inbox`, call it from the tick in `Lagrange.Loop.Watch`, and add the settings to `Lagrange.Loop.Config`. Oracle: a pass that keys the send by item alone never repeats; one keyed by tick sends twice on S1. {tokens: 80000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/escalate_items_test.exs test/lagrange/loop/inbox_same_ask_test.exs` green, S1 and S2 red on the base.

## 2. The figures

- [ ] 2.1 After 1.1, write `coding-loop/FR-574/S1` first in `packages/lagrange_loop/test/lagrange/loop/item_age_metrics_test.exs`, then add the columns to `metrics` and the line to `status` and the brief. Oracle: a p50 over all items, closed ones too, reads lower than S1 expects. {tokens: 80000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/item_age_metrics_test.exs test/lagrange/loop/status_metrics_test.exs` green.

## 3. Figures and gates

- [ ] 3.1 Before 1.1 lands, read the open orchestrator and person items on the RESHER and Lagrange watches with their ages, and record the oldest and the count over 60 minutes under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the command are written here. {tokens: 15000} {no-behavior: a measurement} {tier: standard}
- [ ] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate raise-an-unseen-item-past-its-age --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
