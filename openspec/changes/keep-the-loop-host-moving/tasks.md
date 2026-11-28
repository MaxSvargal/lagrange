## 1. Slots and repairs (`coding-loop/FR-1505`, `coding-loop/FR-1506`)

- [ ] 1.1 `stop` returns the loop's slot, and a take returns a slot whose owner loop has ended or whose OS pid is gone; `slot_waits/5` lists only live holders; tests S1-S3 of FR-1505 on a one-slot pool (stopped holder, ended holder, dead pid). {tokens: 60000}
  Verify: `mix test test/lagrange/loop/slot_release_test.exs` in `packages/lagrange_loop`.
- [x] 1.2 A repair commit with an empty diff records `repair_empty` and does not count toward the park limit; test S1 of FR-1506. {tokens: 50000}
  Verify: `mix test test/lagrange/loop/empty_repair_test.exs`.

## 2. Who an item is for (`coding-loop/FR-1507`)

- [x] 2.1 A finish-gate park and a `pushed=false` landing each open an orchestrator item; test S1 and S2 of FR-1507. {tokens: 50000}
  Verify: `mix test test/lagrange/loop/finish_item_addressee_test.exs`.

## 3. The loop host's toolchain (`coding-loop/FR-1508`)

- [x] 3.1 The `loop_host` role defaults `lagrange_toolchain_phx_new_accounts` to `[lagrange_loop_owner.name]`; test S1 of FR-1508 in the role's render test. {tokens: 30000}
  Verify: `mix test` of the loop_host role test in `packages/lagrange_host`.

## 4. Gates

- [x] 4.1 `mix precommit`. {tokens: 10000}
