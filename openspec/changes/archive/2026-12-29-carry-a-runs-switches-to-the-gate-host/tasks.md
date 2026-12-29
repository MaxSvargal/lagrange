## 1. Client

- [x] 1.1 In `Gatehouse.HeavyRun.Remote.run/2`, build the gate's arguments from the ticket: `--keep-going` when `GATEHOUSE_KEEP_GOING=1`, the step's `--files` after `step:*`; oracle: `testing/FR-1835/S1` and S2 in `packages/gatehouse/test/gatehouse/heavy_run_remote_test.exs` against a stub `ssh`
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/heavy_run_remote_test.exs` green, placing `testing/FR-1835/S1` and `testing/FR-1835/S2`.
  Verified: 3 passed; `Remote.start/4` and `mix gatehouse.remote --files` carry the same switches as `run/2`.
  Fault-injection: `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex` -- `start/4` sending neither `--keep-going` nor `--files`.
  Caught-by: `packages/gatehouse/test/gatehouse/heavy_run_remote_test.exs` -- `testing/FR-1835/S1` "GATEHOUSE_KEEP_GOING=1 sends --keep-going with the gate" and `testing/FR-1835/S2`, red (1/3).

## 2. Host

- [x] 2.1 `lagrange-lane-gate` takes `--files PATH...` after `step:*` and `precommit-step:*`, rejects `..` and absolute paths, and runs `mix gatehouse.step NAME --files ...`; oracle: the script's bats or shell test for S2
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_lane_gate_test.exs --include local_play --only scenario:testing/FR-1835/S1 --only scenario:testing/FR-1835/S2` green; the host also takes `--keep-going` as `GATEHOUSE_KEEP_GOING=1`, and keys a run and its green verdict on the files too.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- the step run keeping `--all` with `--files` given.
  Caught-by: `packages/lagrange_host/test/loop_host_lane_gate_test.exs` -- `testing/FR-1835/S2` "a precommit-step with --files runs light on those files", red (0/1).

## 3. Gates

- [x] 3.1 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0 {no-behavior: gate runs; no logic}
  Verified: precommit (`GATEHOUSE_BASE=train/1210b env -u LAGRANGE_ORCHESTRATOR mix precommit`, the lane's one gate run) exit 0: "precommit: green on base train/1210b at 467565d78, tree 15b975aab34c" (HEAD 328d8b4b23; 0 failed, 3 warned, none of them this lane's); `mix openspec.check` exit 0; `mix gatehouse.openspec.ids` exit 0, 0 id collisions; `openspec validate carry-a-runs-switches-to-the-gate-host --strict` exit 0.
