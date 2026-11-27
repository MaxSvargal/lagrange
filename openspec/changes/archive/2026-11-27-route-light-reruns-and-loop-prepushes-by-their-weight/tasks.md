## 1. The light rerun

- [x] 1.1 Accept `precommit-step:NAME` in `lagrange-lane-gate` and run it on the precommit branch (design D1); oracle: `testing/FR-1476/S1` and `S2` in `packages/lagrange_host/test/loop_host_lane_gate_test.exs`
  Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_lane_gate_test.exs test/loop_host_lane_gate_*_test.exs` and `mix gatehouse.step shellcheck`
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- `precommit-step:*` ran as `mix gatehouse.heavy -- mix gatehouse.step NAME --all`, so a light rerun waited in the heavy queue
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_test.exs:458 -- "a precommit step reruns on a busy check host at once"
- [x] 1.2 Send a light gate's remote rerun as `precommit-step:NAME` from `Gatehouse.Gates.Overload`; oracle: `testing/FR-1476/S1` in `packages/gatehouse/test/gatehouse/gates_overload_test.exs`
  Verify: `cd packages/gatehouse && mix test test/gatehouse/gates_overload_test.exs` (a seat that refuses the rerun now leaves it to the local seat, design D1)
  Fault-injection: packages/gatehouse/lib/gatehouse/gates/overload.ex -- `kind(:precommit, name)` returned `"step:" <> name`, so a precommit's rerun asked the entry for a heavy step
  Caught-by: packages/gatehouse/test/gatehouse/gates_overload_test.exs:149 -- "a precommit step reruns on a busy check host at once"

## 2. The wait notes

- [x] 2.1 Print the heavy run's wait notes through one tagged request and leave them out of `Gatehouse.HeavyRun.Bound`'s output (design D2); oracle: `testing/FR-1477/S1` and `S2` in `packages/gatehouse/test/gatehouse/heavy_hold_bound_test.exs`
  Verify: `cd packages/gatehouse && mix test test/gatehouse/heavy_hold_bound_test.exs test/gatehouse/budget_test.exs test/gatehouse/heavy_order_test.exs test/gatehouse/heavy_run_test.exs test/gatehouse/heavy_run_turns_test.exs test/gatehouse/heavy_seat_holder_test.exs test/gatehouse/host_heavy_seat_test.exs test/gatehouse/gate_slot_test.exs` (the notes still print on stderr, through the watchdog inside a holder)
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/bound.ex -- the wait note request set `output?: true`, so a holder that only waited was never quiet
  Caught-by: packages/gatehouse/test/gatehouse/heavy_hold_bound_test.exs:222 -- "a holder that only waits on another seat ends"

## 3. The loop prepush

- [x] 3.1 Route the loop's staging and landing prepush through `Route.decide/4` (design D3); oracle: `coding-loop/FR-729/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/gate_route_test.exs`
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_route_test.exs test/lagrange/loop/staging_test.exs test/lagrange/loop/runner_events_test.exs`
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate.ex -- `route?("prepush", _opts)` returned false, so a staging prepush never asked the route
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_route_test.exs:296 -- "a staging prepush on a loaded loop host goes to the check host"

## 4. The lane-gate seats

- [x] 4.1 Refuse a heavy gate in `lagrange-lane-gate` when heavy gates hold all lane-gate seats but one (design D4); oracle: `deployment/FR-527/S1` and `S2` in `packages/lagrange_host/test/loop_host_lane_gate_test.exs`
  Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_lane_gate_test.exs test/loop_host_lane_gate_*_test.exs` (31 tests; the lane-gate tests' converge now names `lagrange_loop_stable_tag`, which the role installs and the tests had left at `/usr/local/bin`)
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the heavy refusal compared the heavy holders with `$seats` instead of `$((seats - 1))`
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_test.exs:395 -- "a precommit finds a seat while prepushes wait in the heavy queue"

## 5. Docs and gates

- [x] 5.1 Say in `docs/agents/testing-runs.md` that a light rerun stays light and that wait notes are not activity; add a `packages/gatehouse/CHANGELOG.md` entry; oracle: `mix gatehouse.step doc_links` passes
  Verify: `mix gatehouse.step doc_links` and `mix gatehouse.step text` (documentation only, no behavior)
- [x] 5.2 Run `mix precommit` and `openspec validate route-light-reruns-and-loop-prepushes-by-their-weight --strict`; oracle: both exit 0
  Verify: `mix precommit` green on base main at a2bfefe28, tree 6df877386ab2, after `mix lagrange.loop rehearse route-light-reruns-and-loop-prepushes-by-their-weight --on server` recorded the rehearsal of 5d1f4a8b; `openspec validate route-light-reruns-and-loop-prepushes-by-their-weight --strict` valid (gates only, no behavior)
