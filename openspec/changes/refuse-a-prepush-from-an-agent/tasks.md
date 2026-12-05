## 1. Gatehouse refuses an agent's prepush

- [x] 1.1 Write `gates/FR-1580/S1` to `S4` first in `packages/gatehouse/test/gatehouse/prepush_grant_test.exs`; S1 and S3 are red on the base, where the prepush starts. Then add `Gatehouse.PrepushGrant` (design D1, D2) and call it from `Gatehouse.Gates.main/3` for `:prepush` and from `Gatehouse.Tests.Lanes` for the full suite. Verify: `cd packages/gatehouse && mix test test/gatehouse/prepush_grant_test.exs`.
  Verify: `cd packages/gatehouse && mix test test/gatehouse/prepush_grant_test.exs test/gatehouse/heavy_queue_test.exs test/gatehouse/tests/ test/gatehouse/gates_test.exs test/mix/tasks/gatehouse_remote_test.exs` (all green; the new file red on S1 and S3 before the calls were added).
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- no `PrepushGrant.refuse!` at `main/3`, the base
  Caught-by: packages/gatehouse/test/gatehouse/prepush_grant_test.exs:49 -- "Expected to catch exit, got nothing"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- no refusal for the full suite, the base
  Caught-by: packages/gatehouse/test/gatehouse/prepush_grant_test.exs:73 -- the full suite started its lanes

## 2. The lane gate refuses an ungranted prepush

- [x] 2.1 After 1.1, write `deployment/FR-2023/S1` to `S3` first in `packages/lagrange_host/test/loop_host_lane_gate_grant_test.exs`, and S4 in `packages/gatehouse/test/gatehouse/prepush_grant_test.exs`; S1 and S3 are red on the base. Then add `--grant` and the heavy-request check to `lagrange-lane-gate` (design D3), pass the grant from `Gatehouse.HeavyRun.Remote`, and `--grant=orchestrator` from `lagrange-trainq`. Verify: the two test files and the existing `loop_host_lane_gate_*_test.exs`.
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_grant_test.exs test/loop_host_trainq_test.exs` (green); `cd packages/gatehouse && mix test test/gatehouse/prepush_grant_test.exs test/mix/tasks/gatehouse_remote_test.exs test/gatehouse/heavy_queue_test.exs` (green). The `local_play` lane-gate tests now pass `--grant=loop-train`; they need Ansible and run in `mix test.tiers`, not here.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- no grant check, the base: `lagrange-lane-gate demo prepush` reads its settings and goes on
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_grant_test.exs:36 -- the ungranted prepush is not refused with 77
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/remote.ex -- no `--grant` in the lane gate's arguments
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_remote_test.exs:126 -- the arguments lack `--grant=person`

## 3. Only the runner holds the grant

- [x] 3.1 After 1.1, write `coding-loop/FR-2018/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/prepush_grant_test.exs`; S1 and S2 are red on the base. Then set the grant in `Lagrange.Loop.Gate.check/4` for a prepush, `loop-verdict` from the runner's finish grade, and unset it in `Lagrange.Loop.Agent.Cli`'s fixed environment. Verify: that test file and `test/lagrange/loop/gate_test.exs`.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/prepush_grant_test.exs test/lagrange/loop/gate_remote_test.exs test/lagrange/loop/gate_check_test.exs test/lagrange/loop/gate_route_test.exs test/lagrange/loop/cli_tier_test.exs test/lagrange/loop/finish_repair_test.exs test/lagrange/loop/staging_test.exs` (70 tests, green).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex -- `GATEHOUSE_PREPUSH_BY` left out of the turn's unset variables
  Caught-by: packages/lagrange_loop/test/lagrange/loop/prepush_grant_test.exs:28 -- the coder turn inherited `by=loop-train`
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate.ex -- no grant on the runner's prepush, the base
  Caught-by: packages/lagrange_loop/test/lagrange/loop/prepush_grant_test.exs:48 -- `agent|unset|prepush`

## 4. Docs

- [x] 4.1 After 1.1, say in the lane protocol skill, its references, the orchestrator's lane brief and `docs/agents/gates.md` that lanes and agents never run a prepush, that a lane hands back with `prepush=skipped`, and that the train or the loop runs the one prepush; remove every instruction telling a lane or an agent to run one. Verify: `git grep -n -i prepush -- packages/gatehouse_openspec/priv docs/agents` shows no instruction to a lane or an agent to run one. {no-behavior: documentation}
  Verify: `git grep -n -i prepush -- packages/gatehouse_openspec/priv docs/agents` read through: the lane protocol, its hand-back reference, the lane brief, the reviewer skill and references, `docs/agents/gates.md`, `testing.md`, `CLAUDE.md` and gatehouse's usage rules say lanes and agents never run a prepush and hand back with `prepush=skipped`; no instruction to a lane, reviewer or agent to run one is left.
