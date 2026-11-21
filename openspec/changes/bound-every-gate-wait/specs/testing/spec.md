## ADDED Requirements

### Requirement: `testing/FR-1397` - every child a gate starts is bounded and reaped

Each child command that gatehouse or a gate step in `ops/lib` starts SHALL
run in a process group of its own. It SHALL be ended when it has printed
nothing and used no CPU for `heavy_run: [hang_minutes:]` (30 when unset, no
bound at 0), or when a deadline its caller gives passes. When the child
exits, or a bound ends it, its whole group SHALL be ended (TERM, then KILL
10 s on) and its output closed, so the caller gets the exit status within
that grace whatever a process the child started still holds open. A hung
child SHALL end with exit 124 and the last line `hung: printed nothing and
used no CPU for N minutes: COMMAND in DIR`, and a child past its deadline
with exit 124 and `timed out after N minutes: COMMAND in DIR`. The source
rules SHALL refuse a call that starts a command outside the runner in
`packages/gatehouse/lib` and `ops/lib`.

#### Scenario: a grandchild holds the output after the child exits {#testing/FR-1397/S1}
- **GIVEN** a child `sh -c 'sleep 600 & echo started; exit 3'` whose `sleep` keeps the output open
- **WHEN** a gate runs it
- **THEN** the caller gets exit 3 and `started` within 12 s, and no process of the child's group is left

#### Scenario: a quiet child is ended {#testing/FR-1397/S2}
- **GIVEN** `hang_minutes` set to a few seconds and a child that prints one line and then sleeps
- **WHEN** a gate runs it
- **THEN** the caller gets exit 124, the line and the hung line naming the command and its directory, and no process of its group is left

#### Scenario: a busy child is not hung {#testing/FR-1397/S3}
- **GIVEN** `hang_minutes` set to a few seconds and a child that prints nothing and spins on CPU for twice that, then exits 0
- **WHEN** a gate runs it
- **THEN** the caller gets exit 0

#### Scenario: a child past its deadline is ended {#testing/FR-1397/S4}
- **GIVEN** a caller deadline of 2 s and a child that prints a line each 100 ms forever
- **WHEN** a gate runs it
- **THEN** the caller gets exit 124 and the `timed out after` line within 13 s, and no process of its group is left

#### Scenario: a bare spawn is refused {#testing/FR-1397/S5}
- **GIVEN** a file under `packages/gatehouse/lib` that calls `System.cmd("mix", ["test"])`
- **WHEN** the source rules run over it
- **THEN** they report that call with its file and line and name the runner as the fix

### Requirement: `testing/FR-1398` - the overload rerun and the remote streams end a hang

The overload rerun of `testing/FR-1349`, on the local seat or a remote one,
and the stream of a run on a remote seat (`testing/FR-1347`) or of a
precommit offload SHALL each end at the quiet bound of `testing/FR-1397`,
with the remote's `ssh` process ended. A rerun that ends so SHALL fail its
step with the first run's text and the hung line naming the seat and the
command, and the gate SHALL go on to its verdict.

#### Scenario: a local rerun that hangs fails its step {#testing/FR-1398/S1}
- **GIVEN** `hang_minutes` set to a few seconds, a step that fails at a load over the ceiling, and a rerun command that exits while a process it started keeps the output open and idles
- **WHEN** the gate runs
- **THEN** the gate exits non-zero within the bound plus 12 s, and the step's report holds the first run's text and the hung line naming the local seat and `mix gatehouse.step NAME --all`

#### Scenario: a remote stream that goes quiet is ended {#testing/FR-1398/S2}
- **GIVEN** `hang_minutes` set to a few seconds and a remote seat whose `lagrange-lane-gate` prints its seat line and then nothing
- **WHEN** a run is sent to that seat
- **THEN** the run ends with the hung line naming the seat and the gate, and no `ssh` process of the run is left

### Requirement: `testing/FR-1399` - a waiting gate prints a heartbeat

A gate that has printed nothing for 60 s while it waits on running steps,
on a seat for an overload rerun, or on that rerun SHALL print one line
naming the gate, its time so far, and each step it waits on with its time
and the age of its last output.

#### Scenario: a long quiet step gets a heartbeat {#testing/FR-1399/S1}
- **GIVEN** the heartbeat interval set to 1 s and a step that prints nothing for 3 s
- **WHEN** the gate runs
- **THEN** its output holds at least two heartbeat lines naming that step, and none while the step prints at least once a second

### Requirement: `testing/FR-1400` - gate code never moves the VM's working directory

While a gate runs, no gatehouse or `ops/lib` code in the gate's VM SHALL
change the VM's working directory; it SHALL pass the directory to the
child (`cd:`) or use absolute paths. A step whose Mix task Mix would run
once per umbrella child inside the gate's VM SHALL run as a child process
instead. When a step lands and the VM's working directory is no longer the
gate's root, the gate SHALL set it back and fail that step with a message
naming the directory it found.

#### Scenario: a remote run leaves the directory alone {#testing/FR-1400/S1}
- **GIVEN** a remote seat run of a checkout other than the working directory, and a step beside it that reads a relative path every 10 ms
- **WHEN** both run
- **THEN** every read finds the file and the working directory is the gate's root throughout

#### Scenario: a step that moves the directory is named {#testing/FR-1400/S2}
- **GIVEN** a step that changes the working directory and does not change it back
- **WHEN** the gate runs
- **THEN** that step fails naming the directory, and the steps after it start in the gate's root

#### Scenario: a bare directory change is refused {#testing/FR-1400/S3}
- **GIVEN** a file under `packages/gatehouse/lib` that calls `File.cd!(dir, fun)`
- **WHEN** the source rules run over it
- **THEN** they report that call with its file and line

### Requirement: `testing/FR-1401` - a green overload rerun lets its dependents run

When the overload rerun of `testing/FR-1349` passes, each step the first
red blocked, and whose other blockers all passed, SHALL run on the same
tree before the gate's verdict, and its own result SHALL replace the
block.

#### Scenario: dependents run after a green rerun {#testing/FR-1401/S1}
- **GIVEN** a step A that fails over the load ceiling and passes on its rerun, and a step B that needs A
- **WHEN** the gate runs
- **THEN** B runs after the rerun, the report shows A as `ENVIRONMENT (overload)` and B as passed, and the gate passes

#### Scenario: a dependent with another red blocker stays blocked {#testing/FR-1401/S2}
- **GIVEN** A as in S1, a step C that fails under the ceiling, and a step B that needs A and C
- **WHEN** the gate runs
- **THEN** B stays blocked by C alone, and the gate fails naming C
