## ADDED Requirements

### Requirement: `coding-loop/FR-1637` - the lane gate runs the `:local_play` files of a lane's diff or names them unrun

The `affected` step of a lane gate SHALL, when the lane's diff holds a test file tagged `:local_play` or changes `packages/lagrange_host/priv/**`, run those test files with `--only local_play` through their package's tier lane on a seat that can run a local play. When no seat can, the step SHALL name each such file in its result as `local_play not run` and SHALL NOT report those files as passed. The plain `mix test`, `test.affected` and `prepush` SHALL keep holding `:local_play` back (`testing/FR-1188`).

#### Scenario: a diff with a local_play file runs it {#coding-loop/FR-1637/S1}
- **GIVEN** a lane whose diff adds a `:local_play` test file and a stub seat that can run a play
- **WHEN** the lane gate runs `precommit-step:affected`
- **THEN** the stub ran that file with `--only local_play` and its result is in the step's Result

#### Scenario: no capable seat names the file unrun {#coding-loop/FR-1637/S2}
- **GIVEN** the same diff and seats that all refuse a play
- **WHEN** the step runs
- **THEN** the Result names the file as `local_play not run`, the file is not counted as passed, and the step's exit stays that of the other files

| Item | Baseline | Target |
|---|---|---|
| `:local_play` files of a lane's diff run by a lane gate (2026-11-28) | 0 | all, or named unrun |

## Impact

- `packages/gatehouse` (the affected step), `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`, `ops/tiers.exs`.
