## 1. Replay under the recorded version

- [x] 1.1 Test first: a recording imported for a run under one version replays when the host's version differs. Then read the version from the run's imported recordings in `dispatch/4`. Oracle: without the change the call misses and fails the run. {tokens: 20000}
  Verify: `mix test test/lagrange/engine/executor/replay_version_test.exs` (in packages/lagrange_engine) passes, placing the contract's scenarios (S1–S4).

## 2. Gates

- [x] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
