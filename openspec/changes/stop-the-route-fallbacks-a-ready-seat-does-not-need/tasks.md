## 1. Route a commit the seat already holds (target: 0 empty-bundle refusals)

- [x] 1.1 First find, in the loop host's gate logs, an empty-bundle refusal from a client that has c8037109b (`packages/gatehouse/priv/mix/gate_slot.exs:1143-1157`); with none, drop `coding-loop/FR-770` from the proposal, spec, contract and this task instead. Then Write `coding-loop/FR-770/S1` and `S2` first in `packages/gatehouse/test/gatehouse/gate_slot_offload_test.exs`, with a fixture mirror that already holds the run's commit. S1 is red on the base, which refuses with "Refusing to create empty bundle". Then make `Offload.bundle/2` and the lane gate send and accept the commit name (design D1). Verify S1 and S2. Oracle: a client that still runs `git bundle create` over an ancestor fails S1. {tokens: 25000}
  Verify: the refusal exists with c8037109b: `~/loops/resher/deps/lagrange` was at 6c7f0bad2 (holds c8037109b) from 2026-11-22 09:18 +0300, and `~/loops/_loop/gates/65a9ed42-precommit-f3c3f53.log:2079` (2026-11-24) and `38ff3e93-precommit-f3c3f53.log:929` still print "the bundle failed (fatal: Refusing to create empty bundle.)", so FR-770 stays. The lane gate already takes `GATE --commit=SHA` (`testing/FR-1524`); the client now sends a held commit, or the parent of an unchanged snapshot, by name with no bundle, in `Offload.send_tree/5` and `Remote.run/2`. S1 red on b8edf5b07, S1 and S2 green on the 178 `precommit-step:affected` of this task's commit.
  Fault-injection: packages/gatehouse/priv/mix/gate_slot.exs -- `held/2` answers nil, so every run goes as a bundle
  Caught-by: packages/gatehouse/test/gatehouse/gate_slot_offload_test.exs:165 -- "a tree equal to its base runs on the seat by its commit name"

## 2. Answer the seat report from current code (target: 0 "no executable named seat")

- [ ] 2.1 Write `coding-loop/FR-771/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_warm_test.exs`, with a first clone left at a commit older than the `seat` subcommand. S1 is red on the base. Then fast-forward an idle first clone before the answer (design D2). Verify S1 and S2. Oracle: an answer from the stale checkout fails S1. {tokens: 25000} {tier: standard}

## 3. One kind name and no borrowed tie (target: 0 unnamed borrowed estimates)

- [x] 3.1 Write `coding-loop/FR-772/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_route_test.exs`. S1 is red on the base, where 178's `step:precommit` rows are not read for `mix precommit`. Then unify the kind and mark borrowed figures (design D3). Verify S1 and S2. Oracle: a route that sends a tie against a borrowed figure to local fails S2. {tokens: 20000}
  Verify: `Seat.kind/1`, `Seat.record/4`, `Seat.history/0` and `Seat.ticket_kind/1` read `step:precommit` as `mix precommit`, the kind the loop gate asks (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:29`) and the loop host's rows carry, so 178's existing rows count; a borrowed figure prints `(borrowed)` and is weighed without transport, and a tie against it goes to the lower load per core. S1 and S2 red on b8edf5b07, green on the 178 `precommit-step:affected` of this task's commit with the other `Gatehouse.HeavyRouteTest` cases.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/route.ex -- a borrowed remote's finish keeps its transport, so the tie goes to local
  Caught-by: packages/gatehouse/test/gatehouse/heavy_route_test.exs:325 -- "a borrowed tie goes to the seat with the lower load per core"

## 4. No SSH to the loop host itself (target: 0 self-asks)

- [x] 4.1 Write `coding-loop/FR-773/S1` first in `packages/gatehouse/test/gatehouse/heavy_host_seats_test.exs`, with a hand-back row naming this host and user. S1 is red on the base, which asks it over SSH. Then drop such a seat in `Remote.seats/2` (design D4). Verify S1. Oracle: a seat list that still holds the row fails S1. {tokens: 10000}
  Verify: `Remote.seats/2` drops a seat whose user is `$USER` (or none) and whose host is `localhost`, this machine's host name or an address of its interfaces; no name is looked up, so a route asks no resolver. S1 red on b8edf5b07 (the row `gate@127.0.0.1` stayed a seat), green on the 178 `precommit-step:affected` of this task's commit with the `testing/FR-1437` and `FR-1444` cases.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/remote.ex -- `self?/1` compares the host only, so another user's row on this host is dropped too
  Caught-by: packages/gatehouse/test/gatehouse/heavy_host_seats_test.exs:87 -- "the hand-back row on its own host and user is not a remote seat"
