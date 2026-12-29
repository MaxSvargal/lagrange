## ADDED Requirements

### Requirement: `testing/FR-2073` - the environment reader of a test build works without the test kit

`Lagrange.Env` compiled for `:test` (`testing/FR-049`) SHALL read `LagrangeTestKit.Env` only when that module is loadable
at the call, and otherwise SHALL read the node's OS environment as the build for any other environment does, so a node
that runs test-compiled code without the test kit, such as a loop command on a lane-gate seat, never fails on the read.

#### Scenario: a node without the test kit reads the OS environment {#testing/FR-2073/S1}
- **GIVEN** `Lagrange.Env` compiled for `:test`, on a node whose code path holds no `LagrangeTestKit.Env`, and `LAGRANGE_ENV_PROBE=from-os` in its environment
- **WHEN** `get/2`, `all/0` and `child/0` are called
- **THEN** the first two read `from-os` and the last returns `[]`, and none raises
