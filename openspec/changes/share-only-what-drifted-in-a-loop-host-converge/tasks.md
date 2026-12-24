## 1. The play

- [ ] 1.1 Write `deployment/FR-524/S1` to `S3` first in `packages/lagrange_host/test/loop_host_share_test.exs`, a fixture converge in the way of `loop_host_no_change_test.exs`, with the rows `demo` and `fresh`, a pool user, and a fixture `_loop/slots/demo-1a2b3c4d/1`. S3 is red on the base, which repairs `lib/a.ex` inside the slot, and S1 is red because the task runs once per row. Then move the sharing script from `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml` into one task in `account.yml` after the "Each repository" include, by design D1, and add the prune of design D2. Keep `core.sharedRepository` and the home's access entries in `repo.yml`. Oracle: a prune at `$loop_root/*/*` leaves the slot directory `1` without set-group-ID in S3. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_share_test.exs test/loop_host_no_change_test.exs test/loop_host_pool_test.exs` green.
- [ ] 1.2 After 1.1, write `deployment/FR-526/S1` and `S2` first in the same file, with an active fixture unit for `demo` and a stub `chgrp` on the account's `PATH` that exits 1 for one entry. S2 is red while a failed repair fails the play. Then add the `warning:` and the failure handling of design D4, and assert the task order from the play's recorded output. Oracle: a sharing task placed back before the "Each repository" include orders it before the restart in S1. {after: 1.1} {tokens: 25000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_share_test.exs test/loop_host_checkouts_test.exs` green.

## 2. The slot

- [x] 2.1 Write `deployment/FR-525/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/slot_share_test.exs`, with a fixture pool, a stub coder that records the slot's modes when called, and a run whose coder names a pool user (S1) or none (S2). S1 is red on the base, which hands the slot over as it is. Then add the slot share of design D3 where the runner takes a slot for a pool user's run, and `repaired` on the take's `prepared` event (`Lagrange.Loop.Prepared`). Oracle: a share run after the coder starts records `0644` in the stub's record in S1; one run for every take repairs the file in S2. {tokens: 35000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/slot_share_test.exs test/lagrange/loop/slot_wait_test.exs test/lagrange/loop/parked_slot_test.exs` green.
  Fault-injection: `share:` dropped from the runner's slot take in `place/6`
  Caught-by: `deployment/FR-525/S1`

## 3. Gates and the real host

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate share-only-what-drifted-in-a-loop-host-converge --strict`, then a prepush on the check host on the current main. Verify each exits 0. {after: 2.1} {tokens: 15000} {no-behavior: gate runs; no logic} {tier: standard}
- [ ] 3.2 After 3.1 lands, run `mix host.converge --host dev-server --tags loop_host` twice on dev1, the second time with nothing changed, and record MEASURED in `docs/agents/measurements.md`: each converge's wall time against the 30-minute baseline, the sharing task's time, and the time from the converge's start to the watch unit's restart. Verify the row names the host, the time and whether the second converge reported `changed=0`. {after: 3.1} {no-behavior: a measurement; the logic is graded by 1.1 to 2.1} {tokens: 10000} {tier: standard}
