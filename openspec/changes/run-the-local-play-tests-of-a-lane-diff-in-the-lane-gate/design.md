## Context

Risk text D4 of lane lgroute-1128 (`~/lanes/lgroute-1128.md`, "Risks as draft texts"): "Lane-gate script tests are :local_play and run on no gate a lane can reach (178 affected excludes local_play, 130 runs no tests). Route :local_play files of a lane's diff to a host that runs them, or the lane-gate script ships unproven." It is the most urgent of the lane's texts: `coding-loop/FR-771` landed with its tests unrun.

## Decisions

- D1: the route is a new part of `precommit-step:affected`, not a new gate name, so lanes that already attach to it get the result with no new command. The part reads the diff's `:local_play` files with `LagrangeTestKit.Lanes.tagged?/2` (`ops/test/gates/local_play_test.exs`).
- D2: which seat can run a play is decided by the seat itself (`host-converged` marker absent, a container runtime present), reported in the seat report, so the route needs no host list.
- D3: an unrun file is a named line in the Result, not a red: a lane on a host with no capable seat must not be blocked, only unable to claim the scenarios.
- Open for the approving person: the capable seat. The loop host runs `:local_play` in a rootless container recipe; whether 178 or another check host takes it is a deployment decision this draft does not make.

## Evidence

- Code read on origin/main 0e44df1a5: `ops/tiers.exs:47-53` (local_play tier: needs Ansible, `mix test.tiers`, "a plain `mix test`, `mix test.affected` and `prepush` hold it back"), `ops/test/gates/local_play_test.exs:93-110` (`testing/FR-1188/S1`: no gate lane runs a local play), `packages/lagrange_host/test/test_helper.exs:6` (`exclude: [:integration_docker, :local_play]`), `packages/lagrange_host/lib/lagrange_host/config.ex:8` (converged marker).
- MEASURED by lane lgroute-1128, not re-measured: the 178 `precommit-step:affected` of the tip ran 1201 of 2092 files green and none of the `:local_play` ones; `loop_host_lane_gate_warm_test.exs` is `@moduletag :local_play`; task 2.1 of FR-771 stayed unticked for that reason.
- Related lane state (reported by earlier lanes, not re-run): a rootless container recipe runs `:local_play` on the loop host; its 178 route does not exist.
