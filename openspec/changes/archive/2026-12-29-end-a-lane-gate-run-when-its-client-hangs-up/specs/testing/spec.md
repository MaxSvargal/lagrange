## ADDED Requirements

### Requirement: `testing/FR-1405` - a lane-gate client gives up a silent host

Every `ssh` that gatehouse opens to `lagrange-lane-gate`, the precommit
offload of `testing/FR-1247` and the remote seat of `testing/FR-1347` and
`testing/FR-1350` (its report, its heavy verbs and its runs), SHALL pass
`-o ServerAliveInterval=15 -o ServerAliveCountMax=4` beside its present
options, so a host that stops answering ends the call within about a minute
and the host sees the session close (`deployment/FR-446`). A run the host
started whose `ssh` then exits 255 SHALL end non-zero with a line naming the
host and the lost connection, and SHALL record no pass for its tree.

#### Scenario: both clients keep the session alive {#testing/FR-1405/S1}
- **GIVEN** a stub `ssh` on `PATH` that records its arguments
- **WHEN** a precommit offloads to the host, and a remote seat is asked for its report and runs a prepush
- **THEN** every recorded call carries `ServerAliveInterval=15` and `ServerAliveCountMax=4`

#### Scenario: a lost host after the start is no pass {#testing/FR-1405/S2}
- **GIVEN** a stub `ssh` that prints the host's seat line for tree T and then exits 255
- **WHEN** a precommit offloads tree T to it
- **THEN** the command exits non-zero, its last line names the host and the lost connection, and a later local precommit of T does not find it passed
