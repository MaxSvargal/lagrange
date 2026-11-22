## 1. Route a commit the seat already holds (target: 0 empty-bundle refusals)

- [ ] 1.1 First find, in the loop host's gate logs, an empty-bundle refusal from a client that has c8037109b (`packages/gatehouse/priv/mix/gate_slot.exs:1143-1157`); with none, drop `coding-loop/FR-770` from the proposal, spec, contract and this task instead. Then Write `coding-loop/FR-770/S1` and `S2` first in `packages/gatehouse/test/gatehouse/gate_slot_offload_test.exs`, with a fixture mirror that already holds the run's commit. S1 is red on the base, which refuses with "Refusing to create empty bundle". Then make `Offload.bundle/2` and the lane gate send and accept the commit name (design D1). Verify S1 and S2. Oracle: a client that still runs `git bundle create` over an ancestor fails S1. {tokens: 25000}

## 2. Answer the seat report from current code (target: 0 "no executable named seat")

- [ ] 2.1 Write `coding-loop/FR-771/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_warm_test.exs`, with a first clone left at a commit older than the `seat` subcommand. S1 is red on the base. Then fast-forward an idle first clone before the answer (design D2). Verify S1 and S2. Oracle: an answer from the stale checkout fails S1. {tokens: 25000}

## 3. One kind name and no borrowed tie (target: 0 unnamed borrowed estimates)

- [ ] 3.1 Write `coding-loop/FR-772/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_route_test.exs`. S1 is red on the base, where 178's `step:precommit` rows are not read for `mix precommit`. Then unify the kind and mark borrowed figures (design D3). Verify S1 and S2. Oracle: a route that sends a tie against a borrowed figure to local fails S2. {tokens: 20000}

## 4. No SSH to the loop host itself (target: 0 self-asks)

- [ ] 4.1 Write `coding-loop/FR-773/S1` first in `packages/gatehouse/test/gatehouse/heavy_host_seats_test.exs`, with a hand-back row naming this host and user. S1 is red on the base, which asks it over SSH. Then drop such a seat in `Remote.seats/2` (design D4). Verify S1. Oracle: a seat list that still holds the row fails S1. {tokens: 10000}
