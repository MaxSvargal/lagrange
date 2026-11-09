## 1. The check

- [x] 1.1 Write `verification/FR-1178/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/ready_test.exs`; red while `Gatehouse.OpenSpec.Ready` does not exist. Then add `packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex` by design D1 to D3. Verify S1 to S4 with `cd packages/gatehouse_openspec && MIX_DEPS_PATH=../../deps mix test test/gatehouse/open_spec/ready_test.exs`. Fault-injection plan: skip the exemption for a task the change's own tasks name; S2 fails on `mix p.new`. Oracle: a check that reads the whole task text instead of the Verify part passes S1 and fails S2's "text outside a Verify step is not read". {tokens: 30000}
- [x] 1.2 Write `verification/FR-1178/S5` first in the same file; red while `Approve.approve/3` returns no `ready:`. Then add `ready:` to `packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex` and print it in `mix gatehouse.openspec.approve`. Verify S5 and `approve_test.exs`. Fault-injection plan: refuse the approval when a finding exists; S5 fails on "approved". Oracle: a report printed only without `--check` passes the library assertion and fails S5's output assertion. {tokens: 15000}

## 2. The loop

- [x] 2.1 Write `verification/FR-1178/S6` first in `packages/lagrange_loop/test/lagrange/loop/ready_skip_test.exs`; red while `Tasks.pick/2` reads only attended and waits-for-a-change. Then make `Lagrange.Loop.Tasks.pick/2` and `Lagrange.Loop.Inbox.withdraw/2` read `Ready.tasks/3`, and delete `skip_reason/2` and its waits regex. Verify S6, `skip_test.exs` and `withdraw_test.exs`. Fault-injection plan: filter the findings to `:waits` alone; S6 fails because 1.1 gets a run. Oracle: a skip that happens after the task's session starts passes the event assertion and fails "only 1.2 gets a run". {tokens: 20000}

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate check-a-change-is-ready-before-its-first-turn --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
