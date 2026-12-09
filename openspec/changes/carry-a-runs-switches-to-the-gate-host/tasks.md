## 1. Client

- [ ] 1.1 In `Gatehouse.HeavyRun.Remote.run/2`, build the gate's arguments from the ticket: `--keep-going` when `GATEHOUSE_KEEP_GOING=1`, the step's `--files` after `step:*`; oracle: `testing/FR-1835/S1` and S2 in `packages/gatehouse/test/gatehouse/heavy_run_remote_test.exs` against a stub `ssh`
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/heavy_run_remote_test.exs` green, placing `testing/FR-1835/S1` and `testing/FR-1835/S2`.

## 2. Host

- [ ] 2.1 `lagrange-lane-gate` takes `--files PATH...` after `step:*` and `precommit-step:*`, rejects `..` and absolute paths, and runs `mix gatehouse.step NAME --files ...`; oracle: the script's bats or shell test for S2

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0
