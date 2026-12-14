## 1. The drivers (`coding-loop/FR-2690`, `coding-loop/FR-2691`)

- [x] 1.1 Write `coding-loop/FR-2690/S1` to `S3` in `packages/gatehouse/test/gatehouse/merge_drivers_test.exs` with a temporary repository and the registered `po` driver; S1 is red on the base, where `.po` merges as text. Then add `Gatehouse.MergeDrivers.Po`, `priv/po_merge.exs`, the `po` keys of `config/1` and of the root `mix.exs` setup, and the `.gitattributes` line of `mix gatehouse.install` by design D1 to D3. {tokens: 30000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/gatehouse/test/gatehouse/merge_drivers_test.exs,packages/gatehouse/test/mix/tasks/gatehouse_install_project_test.exs --wait 1800` green.
  Fault-injection: packages/gatehouse/lib/gatehouse/merge_drivers/po.ex:49 -- a `pick/4` clause before the conflict clause kept ours for a key both sides changed differently
  Caught-by: packages/gatehouse/test/gatehouse/merge_drivers_test.exs:202 -- "a msgid both sides changed differently stays marked, the rest merges" (the merge passed, no markers)
- [x] 1.2 Write `coding-loop/FR-2691/S1` and `S2` in the same file with a `mix run --no-mix-exs -e` writer; S1 is red on the base, which fails "has no writer". Then add `merge_writers:` to `Gatehouse.Config` and run its tasks in `regenerate/3` by design D4. {tokens: 20000} {tier: standard}
  Verify: as 1.1.
  Fault-injection: packages/gatehouse/lib/gatehouse/merge_drivers.ex:127 -- `run_writers/3` returned `:ok` for any paths without running a `merge_writers:` task
  Caught-by: packages/gatehouse/test/gatehouse/merge_drivers_test.exs:237 -- "a file merge_writers names is rewritten by its task on the merged tree" (`gen.txt` kept a side's text)

## 2. Registration (`coding-loop/FR-2692`)

- [x] 2.1 Write `coding-loop/FR-2692/S1` in `packages/lagrange_loop/test/lagrange/loop/worktree_test.exs`; red on the base, which registers nothing. Then register the drivers in `placed/3` and `warm/3` of `Lagrange.Loop.Worktree`, through `Gatehouse.MergeDrivers.set/2` by design D5. {tokens: 15000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/worktree_test.exs --wait 1800` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/worktree.ex:78 -- `placed/3` no longer called `drivers/1`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/worktree_test.exs:88 -- "a fresh run worktree merges with the drivers mix setup registers" (`git config --get merge.tasks.driver` exited 1)
- [x] 2.2 Write `coding-loop/FR-2692/S2` in `packages/lagrange_host/test/lane_gate_drivers_test.exs`, running the task's own script with a stub `mix`; red on the base, which has no such task. Then add the task to `roles/loop_host/tasks/lane_gate.yml` by design D6. {tokens: 15000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_host/test/lane_gate_drivers_test.exs --wait 1800` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/lane_gate.yml:129 -- dropped the `continue` of an equal key
  Caught-by: packages/lagrange_host/test/lane_gate_drivers_test.exs:43 -- "each seat clone gets the first clone's merge drivers" (the second run printed every key)

## 3. The ship queue (`coding-loop/FR-256`)

- [x] 3.1 Rewrite `coding-loop/FR-256/S1` to `S3` and write `S4`, `S5` in `ops/test/land_test.exs` with the stub `mix`, a local bare remote and an injected queue; S1 and S4 are red on the base, where one red or one conflict stops the whole ship. Then rewrite `Ops.Ship` and `mix lagrange.ship`, and give `Ops.Land.Queue.enqueue/5` its flags, by design D7 to D9; the one check before a push is `mix compile` (owner, 2026-12-12). {tokens: 40000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:ops/test/land_test.exs --wait 1800` green.
  Fault-injection: ops/lib/ship.ex:56 -- the reduce over the branches halted at the first red
  Caught-by: ops/test/land_test.exs:321 -- "ship: a branch that does not compile stays, the next one lands" (`lane/one` did not land)
