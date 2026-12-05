## 1. A landing's own idle floor (`deployment/FR-2027`)

- [ ] 1.1 Write `deployment/FR-2027/S1` to `S3` first in `packages/lagrange_host/test/loop_host_lane_gate_test.exs`; S1 and S3 are red on the base, where a light gate of class land refuses below `LANE_GATE_FLOOR`. Then read `LANE_GATE_LAND_FLOOR` (default 2, at most `LANE_GATE_FLOOR`) in `lagrange-lane-gate`, take the floor of the claim's class in `refusal()`, of a queued run's class from its file name in `may_claim`, and of `--class` in `seats`, and name the floor's setting in the refusal. Render `LANE_GATE_LAND_FLOOR` from `lagrange_loop_lane_gate_land_floor` (default 2) in `lane-gate.env.j2`.
  Verify: `bash -n` and `shellcheck -S warning` on the script; the `:local_play` tier refuses on a converged host (this host and 178), so the scenarios were run against the script itself in a scratch directory with a stub `nproc` of 16 and a fixture load: a land precommit at 3 idle cores runs, a lane precommit is refused naming `LANE_GATE_FLOOR` of 4, `seats --class land` counts 2 free and `seats` 0, a land prepush at the ceiling is refused on the load, a landing floor of 8 runs at 5 idle cores and refuses at 3 naming a floor of 4. The file's tests run in the next `mix test.tiers` on a host that is not converged.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- `floor_of` returns `LANE_GATE_FLOOR` for every class; the land precommit at 3 idle cores exits 75.
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_test.exs "a landing's precommit runs on 3 idle cores and another light gate is refused" (deployment/FR-2027/S1)
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- drop the clamp of `LANE_GATE_LAND_FLOOR` to `LANE_GATE_FLOOR`; a landing floor of 8 refuses at 5 idle cores.
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_test.exs "a landing floor above the floor counts as the floor" (deployment/FR-2027/S3)

## 2. The class and the installs of the loop host's mix (`deployment/FR-2030`, `deployment/FR-2031`)

- [ ] 2.1 The code and its tests landed as the hotfix of lane lgloopflow2-1205 (`lagrange-mix`, the two tests
  "a run asks the lane gate for the class LAGRANGE_MIX_CLASS names, lane by default" and "local.hex, local.rebar and
  archive tasks run here with the real mix" in `packages/lagrange_host/test/loop_host_mix_test.exs`). Tag them with
  `deployment/FR-2030/S1` and `deployment/FR-2031/S1`, and set `LAGRANGE_MIX_CLASS=land` where a landing's fast tier
  calls the mix, so the floor of `deployment/FR-2027` applies to it.
  Verify: `mix test test/loop_host_mix_test.exs` in packages/lagrange_host passes.

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec validate give-a-landing-gate-its-own-idle-floor --strict`. Verify each exits 0. {no-behavior: gate runs}
