## 1. A stopped loop holds nothing (`coding-loop/FR-12423`)

- [x] 1.1 Leave the runs of stopped loops out of what holds a change, in the pick and in the watch's in-progress changes (`coding-loop/FR-12423/S1`, `S2`). {tokens: 10000} {tier: standard}
  Verify: `packages/lagrange_loop/test/lagrange/loop/stop_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tasks.ex -- the pick reads every waiting run
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stop_test.exs -- "resume --change hands the change back"

## 2. The tests wait for their events (`testing/FR-12276`)

- [x] 2.1 Receive a turn's start or its end, and read "does not start" from its looks for a slot (`testing/FR-12276/S1`). {tokens: 8000} {tier: standard}
  Verify: `packages/lagrange_loop/test/lagrange/loop/provider_limits_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/pick.ex -- a provider takes one turn more than its lanes
  Caught-by: packages/lagrange_loop/test/lagrange/loop/provider_limits_test.exs -- "lowered lanes let both running turns complete and bind only new turns"
- [x] 2.2 Name the run's database in the parity profiles (`testing/FR-12276/S2`). {tokens: 4000} {tier: standard}
  Verify: `packages/lagrange_loop/test/host_parity_test.exs` green on a seat with no Docker.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/database.ex -- the profile's `database:` is not read
  Caught-by: packages/lagrange_loop/test/host_parity_test.exs -- "the local and the staging-like host leave the same records"
- [x] 2.3 Bring the two tests of `coding-loop/FR-526` to `coding-loop/FR-10187` and `coding-loop/FR-1983`. {tokens: 4000} {tier: standard}
  Verify: `packages/lagrange_loop/test/lagrange/loop/red_reuse_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- a recorded red is never reused
  Caught-by: packages/lagrange_loop/test/lagrange/loop/red_reuse_test.exs -- "a turn that made no edit runs no gate"
