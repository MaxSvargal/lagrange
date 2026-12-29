## 1. No slot for the loop's VM or read-only commands (`coding-loop/FR-2170`)

- [x] 1.1 Write `coding-loop/FR-2170/S1` and `S2` in `packages/lagrange_host/test/loop_host_mix_test.exs`; then in `lagrange-mix` run the read-only commands before the work-tree test on the newest cached build (else the real mix at nice 19), and on a refused seat compile of `lagrange.loop` take the newest cached build instead of `admit_here`/`run_here`. {tokens: 25000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- keep `admit_here || run_here` for the VM's compile; classify `lagrange.loop metrics` after the work-tree test.
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- :701 `coding-loop/FR-2170/S1` (the slot is locked by the watch) and :731 `coding-loop/FR-2170/S2` (the slot wait line).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_mix_test.exs` green.
- [x] 1.2 Let `mix gatehouse.seat.prune` and the `mix gatehouse.lanes.prune` it starts run at once on the newest cached build, else here, and bound the wait of each timer's unit that starts `mix lagrange.loop` (`scr/001-a-prune-waits-for-a-seat-it-has-no-use-for.md`). {tokens: 25000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- drop the `if makes_room` branch before the seat; drop the line of `run_here` that unsets a cached `MIX_BUILD_PATH`; drop `LAGRANGE_MIX_MAX_WAIT_S=0` from templates/lagrange-steward.service.j2.
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- in this order "a prune of this machine asks no seat, holds no slot and runs on the older build at once", "a prune with no cached build runs here at once and never compiles into its caller's", "every timer's unit that may need a seat's build ends its run instead of waiting for one" (`coding-loop/FR-2170`).
  Verify: as 1.1.

## 2. The slot lease (`coding-loop/FR-2171`)

- [x] 2.1 Write `coding-loop/FR-2171/S1` and `S2` in `packages/lagrange_host/test/loop_host_mix_test.exs`; then let `take_slot` write the holder record, and on no free slot take over the oldest record older than `LAGRANGE_MIX_SLOT_MAX_S` through the next generation file `slot-N.G`, with the stderr and log line. Add `lagrange_loop_mix_slot_max_s: 7200` to the role defaults and `templates/lagrange-mix.env.j2`. {tokens: 20000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- reclaim at any age; signal the holder on reclaim.
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- :784 `coding-loop/FR-2171/S2` (the young slot is reclaimed) and :764 `coding-loop/FR-2171/S1` (the holder is gone).
  Verify: as 1.1.

## 3. Gates and the hosts

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate keep-loop-vms-out-of-the-fallback-slots --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 8000} {tier: standard}
- [ ] 3.2 {needs: person} {no-behavior: a converge} After landing, converge the loop hosts' `loop_mix` tag (or the whole loop_host role until that tag exists). Verify no slot under `/run/lagrange-mix` on 217 is held by a `lagrange.loop` process. {after: 2.1} {tokens: 3000} {tier: standard}
