## Context

`Gatehouse.HeavyRun` holds a loopback port as the heavy lock (`testing/FR-935`). A light run probes that port and waits while it is held (`yield/1`); `GATEHOUSE_HEAVY_YIELD=0` skips the probe. The owner wants no wait and a configurable count.

## Decisions

### D1. Delete the yield, not only its default

Nothing else needs `GATEHOUSE_HEAVY_YIELD`: its only readers were `yield/1` and the suite that set it for its children. `yield/1`, the connect probe `held?/1`, the `light run` wording of `note/3`, the `before_step` of `Gatehouse.Gates.main/3` and the env write in `Recorder.attach/0` go with it. `Gatehouse.Gates.run/2` keeps its generic `before_step:` option.

### D2. The count is `GATEHOUSE_HEAVY_RUNS`

No existing knob fits: `GATEHOUSE_MACHINE_SLOTS` counts scenario slots (`testing/FR-901`) and `GATEHOUSE_HEAVY_PORT` places ports. An integer of at least 1 sets the count; anything else is 1, so a typo never raises the load.

### D3. Seats are ports below the first

Seat `i` is `port - 2i`, and the turn port of a run inside seat `s` is `s + 1`. Seat 0 and its turn port are what they were, so a count of 1 changes nothing, and the slots above `port + 2` do not move. `hold/2` and `turn/2` take the first free seat and, with none free, wait printing the holder of seat 0. A run is inside when its `GATEHOUSE_HEAVY_RUN` token matches the record of a seat that is still listening, so a child of the second holder does not wait.

### D4. The role passes the count to the unit

`prepush.env.j2` gets `PREPUSH_HEAVY_RUNS` from `lagrange_loop_heavy_runs` (default 2) and `lagrange-prepush` sets `GATEHOUSE_HEAVY_RUNS` on the unit with `systemd-run --setenv`, as it does for `DOCKER_HOST`. The loop's other commands are unchanged.

## Reuse record

| Candidate | Verdict |
|---|---|
| `GATEHOUSE_MACHINE_SLOTS` | Not reused: a different resource, as its name says. |
| The `DOCKER_HOST` path through `prepush.env` | Reused for the count. |
| The record file and token per port | Reused per seat. |

## Enforcement

`testing/FR-935/S19` and `S20` run real processes against test ports in `packages/gatehouse/test/gatehouse/heavy_run_test.exs`. `deployment/FR-257/S1` runs the converge and the helper with stubs in `packages/lagrange_host/test/loop_host_prepush_test.exs`.

## Risks / Trade-offs

- [A light run slows a heavy run] -> Accepted by the owner; the heavy run's timeouts were set with the machine to itself, so a flaky timeout under load is a finding to fix in that test.
- [A seat below the first is held by another program] -> The seat is skipped, as an occupied seat; a count of 2 then behaves as 1 until it frees.
