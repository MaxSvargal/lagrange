## 1. Start work while slots sit free (`coding-loop/FR-10010` and `coding-loop/FR-2259` to `coding-loop/FR-2262`)

- [x] 1.1 `Inbox.sync/3`: one read of the open items under a prefix, the missing ones in one bulk insert, a changed reason revised, the rest closed in one atomic update; `Inbox.waits/2`, `Crashes.alert/4` and the watch's `orphaned:` items use it (`coding-loop/FR-10010`). {tokens: 30000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex -- `waits/2` back to `open/2` and `revise/3` per waiting change.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/inbox_sync_test.exs -- `coding-loop/FR-10010/S1` (an unchanged tick of 10 waits costs 21 queries, not 1).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH=../../deps mix test test/lagrange/loop/inbox_sync_test.exs` green.
- [x] 1.2 `Spend`: a same-ask hold on a usage-limit refusal records its window as `until`; `Spend.lapse/2`, run each tick after `HoldLift.lift/3`, lifts it once the window passed with a `lifted` event and a log line; only a later window holds again (`coding-loop/FR-2259`). {tokens: 20000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/spend.ex -- `lapse/2` reads only `hold.until`, never the reason.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/same_ask_window_test.exs -- `coding-loop/FR-2259/S2` (the hold placed with no `until` stays).
  Verify: `mix test test/lagrange/loop/same_ask_window_test.exs test/lagrange/loop/same_ask_test.exs` green.
- [x] 1.3 `Crashes.decide/4`: past the limit, a newest platform crash under other code than the watch runs, or none named, starts once (`coding-loop/FR-2260`). {tokens: 10000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/crashes.ex -- drop the new first clause of `decide/4`'s `cond`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/platform_crash_test.exs -- `coding-loop/FR-2260/S1` (nothing starts under code B).
  Verify: `mix test test/lagrange/loop/platform_crash_test.exs` green.
- [x] 1.4 `Gc.apply/3` ends `failed` each interrupted loop whose owner is gone and that holds no lease, with an `orphaned` event `by: gc`, then reaps; `gc` prints `closed: loop ID` (`coding-loop/FR-2261`). {tokens: 10000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gc.ex -- `close/2` skips the lease check.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gc_close_test.exs -- `coding-loop/FR-2261/S1` (the leased loop ends `failed`).
  Verify: `mix test test/lagrange/loop/gc_close_test.exs test/lagrange/loop/gc_test.exs test/lagrange/loop/gc_ttl_test.exs` green.
- [x] 1.5 The steward's `item` rows (`AskRules.items/2`, read when an entry takes them), the close rules `run_ended` and `orphaned`, the item clause of `rule_gate`, and `HostActions.close/3` for an item row (`coding-loop/FR-2262`). {tokens: 30000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/ask_rules.ex -- the `run_ended` rule skips the `asked?/1` check.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_item_rules_test.exs -- `coding-loop/FR-2262/S1` (the item of a loop whose run waits on its ask closes).
  Verify: `mix test test/lagrange/loop/steward_item_rules_test.exs test/lagrange/loop/steward_ask_rules_test.exs` green.
