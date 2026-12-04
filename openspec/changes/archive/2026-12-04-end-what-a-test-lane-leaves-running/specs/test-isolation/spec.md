## ADDED Requirements

### Requirement: `testing/FR-1522` - a test lane ends every process it started

A gate's test lane SHALL run its VM with an environment marker of its own run. Once the lane's VM has exited, the lane SHALL find every process of the account that carries that marker, or that was seen in the lane's process tree at a sample and still runs with the same start time, and SHALL end each one's process group with SIGTERM and, after 2 s, SIGKILL, and then each process itself. It SHALL NOT signal a process that carries no marker and was never seen in the lane's tree, nor the gate's own process group.

#### Scenario: a test's port child in a session of its own is ended {#testing/FR-1522/S1}
- **GIVEN** a lane whose only test opens a port running `sh -c 'while :; do echo tick; sleep 0.2; done'`, which starts in a session of its own, and ends without closing it
- **WHEN** the lane's VM exits
- **THEN** within 3 s no process with that command remains, and its process group received SIGTERM before any SIGKILL

#### Scenario: a leftover with its environment cleared is still found {#testing/FR-1522/S2}
- **GIVEN** a lane whose test starts `env -i sh -c 'sleep 60'` in a session of its own, seen in the lane's tree at a sample, beside an unrelated `sleep 60` of the same account started outside the lane
- **WHEN** the lane's VM exits
- **THEN** the lane's `sleep` is ended and the unrelated one still runs

### Requirement: `testing/FR-1523` - a lane that leaves a process running fails

A gate's test step SHALL fail a lane that left a process running after its VM exited, even when every test passed. The step's report SHALL name, under the lanes that left the machine or checkout unclean, each such process with its pid, its command and its working directory, so the test that started it can be found.

#### Scenario: a green lane with a leftover fails by name {#testing/FR-1523/S1}
- **GIVEN** the lane of `testing/FR-1522/S1`, whose test passes
- **WHEN** the test step ends
- **THEN** the step fails, and its report names the lane, the `sh` process's pid, its command and its working directory under the test's tmp directory

#### Scenario: a lane that ends what it started stays green {#testing/FR-1523/S2}
- **GIVEN** a lane whose test starts the same `sh` in a session of its own and kills its process group in `on_exit`
- **WHEN** the test step ends
- **THEN** the step passes and its report names no leftover process
