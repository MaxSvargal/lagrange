## 1. Deliveries and orphans

- [x] 1.1 Retry a failed delivery with a backoff and raise one `harness:delivery:` item at the third try (`coding-loop/FR-10180`). Verify: `mix test test/lagrange/loop/delivery_outcome_test.exs test/lagrange/loop/watch_deliver_test.exs` in `packages/lagrange_loop`. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/delivery.ex:162 -- removed the `Inbox.alert` of the third failure, and made `due?/3` always true
  Caught-by: packages/lagrange_loop/test/lagrange/loop/delivery_outcome_test.exs:78 -- a failed delivery is due again after a backoff and its last try raises one harness item
- [x] 1.2 Record an orphan the host caused as a harness stop and read the newest `orphaned` event (`coding-loop/FR-10181`). Verify: `mix test test/lagrange/loop/status_oom_test.exs test/lagrange/loop/watch_orphan_resume_test.exs` in `packages/lagrange_loop`. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex:2739 -- `harness` back to `lapse != nil`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/status_oom_test.exs:77 -- a run unit the host killed is a harness stop, one that failed otherwise is not

## 2. Asks and starts

- [x] 2.1 Hold an escalation naming a slot, seat, deps, template or compile cause on `env:CAUSE` and alert the orchestrator at the third hold (`coding-loop/FR-10182`). Verify: `mix test test/lagrange/loop/blocked_kind_test.exs` in `packages/lagrange_loop`. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/blocked.ex:112 -- `hold/1` back to nil for every escalation
  Caught-by: packages/lagrange_loop/test/lagrange/loop/blocked_kind_test.exs:243 -- an escalation naming a slot, seat, deps, template or compile cause holds as harness
- [x] 2.2 Start a critical change with no mutation run and open one orchestrator notice (`coding-loop/FR-10183`). Verify: `mix test test/lagrange/loop/preflight_test.exs` in `packages/lagrange_loop`. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:159 -- `Preflight.warnings/1` back into the refusal reasons
  Caught-by: packages/lagrange_loop/test/lagrange/loop/preflight_test.exs:49 -- a critical change whose finish names no mutation run starts with one notice

## 3. Memory and pushes

- [x] 3.1 Bound turn and delivery slots by the run slice's headroom over a unit's measured use (`coding-loop/FR-10184`). Verify: `mix test test/lagrange/loop/memory_hold_test.exs test/lagrange/loop/limits_memory_test.exs` in `packages/lagrange_loop`. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/limits.ex:173 -- `slice_slots/3` divided by `cost` only, not the measured mean
  Caught-by: packages/lagrange_loop/test/lagrange/loop/memory_hold_test.exs:71 -- the run slice's headroom over a unit's measured use bounds the slots
- [x] 3.2 Run no check on a push to a GitHub remote, `main` included (`testing/FR-9183`). Verify: `mix test test/gatehouse/githooks_pre_push_tree_test.exs` in `packages/gatehouse`. {tier: deep}
  Fault-injection: packages/gatehouse/priv/githooks/pre-push:27 -- removed the GitHub case
  Caught-by: packages/gatehouse/test/gatehouse/githooks_pre_push_tree_test.exs:155 -- a push of main to a GitHub remote runs no check

## 4. Hand-backs

- [x] 4.1 The steward lands a hand-back whose branch merges into main and compiles through the `mix lagrange.ship` path, a `tasks.md` conflict resolved by keeping main's file and ticking the branch's `[x]` ids; the lane push check judges only the lane's diff through lane lgcheckscope-1218's `openspec.check` scope option. {tier: standard} {no-behavior: moved to docs/agents/later.md}
