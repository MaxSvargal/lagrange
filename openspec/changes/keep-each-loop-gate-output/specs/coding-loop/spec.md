## ADDED Requirements

### Requirement: `coding-loop/FR-263` - a gate run keeps its whole output in a file outside the worktree

Every gate run the loop starts (a task gate, the finish gate, a plan
run's gate, the preflight's proof of the base) SHALL write the whole
output of the gate command, standard output and standard error, to a file
under the `gates` directory of the host profile's `root`, named by the
run or loop, the gate and the first seven characters of the commit it
graded, and SHALL return the file's path as `log` in the check. A second
run of the same name SHALL NOT overwrite the first. Removing the run's
worktree SHALL NOT remove the file. A log that cannot be written SHALL
NOT fail the check; its `log` is nil.

#### Scenario: a failed gate's output outlives its worktree {#coding-loop/FR-263/S1}
- **GIVEN** a gate command that prints a line `boom: the real reason` on standard error and exits 1 in a scratch worktree
- **WHEN** the loop runs the gate and then removes the worktree
- **THEN** the check's `log` names a file outside the worktree that holds `boom: the real reason`, and the file still exists

#### Scenario: a repeat run keeps the first log {#coding-loop/FR-263/S2}
- **WHEN** the loop runs the same gate on the same commit twice
- **THEN** two files exist and each holds its own run's output

### Requirement: `coding-loop/FR-264` - a message that cites a failed gate names its log and, without a finding, shows the output's tail

Every refusal, park, hand-back finding and run event that cites a failed
gate SHALL name the gate's log path. When the gate failed and no finding
parsed from its output, the message SHALL carry the last 20 lines of the
output in place of a bare "failed".

#### Scenario: a base proof that parsed nothing says why {#coding-loop/FR-264/S1}
- **GIVEN** a finish gate on the base that exits 1 and prints 30 lines, the last of which is `mix: cannot compile`, with no `--json` step line
- **WHEN** the preflight refuses the start because the base is red
- **THEN** the refusal names the log path and carries the last 20 of those lines, `mix: cannot compile` among them, and not the first 10

#### Scenario: a park for a red task gate names the log {#coding-loop/FR-264/S2}
- **GIVEN** a task gate that fails with parsed findings and the coder cannot fix them within its attempts
- **WHEN** the runner parks the task
- **THEN** the park's reason names the gate's log path

### Requirement: `coding-loop/FR-265` - each gate run is one run event

Each gate run SHALL record one run event `gate_run` with the gate, the
exit status, the duration in milliseconds and the log path, whether it
passed or not, so that `mix lagrange.loop log` prints it among the loop's
steps.

#### Scenario: the log shows the gate trace {#coding-loop/FR-265/S1}
- **GIVEN** a loop whose task gate failed once and passed on the second run
- **WHEN** a person runs `mix lagrange.loop log`
- **THEN** it prints two `gate_run` lines in order, the first with a non-zero `exit`, the second with `exit=0`, each with `gate`, `duration_ms` and `log`
