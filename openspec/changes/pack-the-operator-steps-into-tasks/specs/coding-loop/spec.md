## ADDED Requirements

### Requirement: `coding-loop/FR-330` - a detached run outlives its shell

`mix lagrange.loop run CHANGE --detach` and `mix lagrange.loop restart CHANGE`
SHALL start the run as a `systemd-run --user` unit carrying the loop's
environment file and the repository's, return at once and print the unit
name and the command that follows it. The run SHALL NOT end when the
invoking shell ends, and a foreground run killed by a timeout SHALL be
recorded as interrupted, not as a failed loop.

#### Scenario: the shell ends and the run goes on {#coding-loop/FR-330/S1}
- **GIVEN** a change ready to run and a host with `systemd-run`
- **WHEN** `run CHANGE --detach` returns and its shell is killed
- **THEN** the unit is still active and `status` shows the run

#### Scenario: no systemd says so {#coding-loop/FR-330/S2}
- **GIVEN** a host without `systemd-run`
- **WHEN** `run CHANGE --detach` runs
- **THEN** it exits 1 naming the missing command and starts nothing

### Requirement: `coding-loop/FR-331` - the inbox shows the whole ask and its RUN id

`mix lagrange.loop inbox --for ADDRESSEE --full` SHALL print each entry for
ADDRESSEE with its whole ask text and the RUN id that `answer RUN TEXT`
takes, so no `log` lookup is needed. Without `--full` the output is
unchanged. The task SHALL record the command's wall time as `MEASURED` and a
ceiling the test holds.

#### Scenario: the answer id is printed {#coding-loop/FR-331/S1}
- **GIVEN** an entry for `orchestrator` whose ask is 600 characters
- **WHEN** `inbox --for orchestrator --full` runs
- **THEN** the output holds all 600 characters and the RUN id

#### Scenario: other addressees stay out {#coding-loop/FR-331/S2}
- **GIVEN** one entry for `orchestrator` and one for `person`
- **WHEN** `inbox --for orchestrator --full` runs
- **THEN** only the first prints

### Requirement: `coding-loop/FR-332` - priority and approve from the loop CLI say where they went

`priority` and `approve` run through the loop CLI in a checkout that is not
on a branch (a detached server checkout) SHALL NOT leave their commit there
alone. They SHALL either land the commit on the mirror's base through
`Lagrange.Loop.Land` or record the change in loop state, and the command
SHALL print which, with the commit or state row.

#### Scenario: a detached checkout lands the commit {#coding-loop/FR-332/S1}
- **GIVEN** a detached checkout of the base and a mirror
- **WHEN** `priority CHANGE 5 --by orchestrator` runs
- **THEN** the mirror's base holds the commit and the output names it

#### Scenario: a failed landing is not silent {#coding-loop/FR-332/S2}
- **GIVEN** a mirror that refuses the landing
- **WHEN** the same command runs
- **THEN** it exits 1 and leaves no commit in the checkout

### Requirement: `coding-loop/FR-333` - a priority commit subject names its change

The subject of a priority commit SHALL name the change and the value. A
change name that makes the subject exceed 72 characters SHALL be cut with
`...` in the subject and given whole in the `Change:` trailer; the subject
SHALL NOT say "a change".

#### Scenario: a long name is cut, not dropped {#coding-loop/FR-333/S1}
- **GIVEN** a change named with 70 characters
- **WHEN** its priority is set to 5
- **THEN** the subject is at most 72 characters, starts with the name's first characters and holds `...`, and the trailer holds the whole name

### Requirement: `coding-loop/FR-334` - one command lands a batch of lane branches

`mix lagrange.loop land BRANCH... --batch NAME` SHALL merge the branches into
a batch branch NAME, run the host prepush on it, import the recorded pass
into the checkout and push main only when the pass is recorded for the batch
head. On a conflict or a red gate it SHALL stop with main unchanged and name
the branch.

#### Scenario: green batch reaches main {#coding-loop/FR-334/S1}
- **GIVEN** two lane branches that merge cleanly and a green prepush
- **WHEN** `land A B --batch b1` runs
- **THEN** main holds the batch head and the pass is recorded for it

#### Scenario: a conflict stops the batch {#coding-loop/FR-334/S2}
- **GIVEN** two branches that conflict
- **WHEN** the same command runs
- **THEN** it exits 1 naming the second branch and main is unchanged

### Requirement: `coding-loop/FR-341` - one command stops a loop

`mix lagrange.loop stop LOOP` SHALL stop the named loop, record it as
stopped by the caller and not as failed, and print the command that starts it
again. A loop that is not running SHALL print "stop: nothing to stop" and
exit 0.

#### Scenario: a running loop is stopped {#coding-loop/FR-341/S1}
- **GIVEN** a running loop
- **WHEN** `stop LOOP` runs
- **THEN** the loop is recorded as stopped, not failed, and the output names the restart command

### Requirement: `coding-loop/FR-342` - answer resumes the run

`mix lagrange.loop answer RUN TEXT` SHALL resume the run that asked, the way
`run --from` does today by hand (the audit cites `loop.md:70`, to be re-read
in the task), and print the unit or process that carries it.

#### Scenario: the run goes on after the answer {#coding-loop/FR-342/S1}
- **GIVEN** a run that waits on an ask
- **WHEN** `answer RUN "yes"` runs
- **THEN** the run continues from the task that asked, with no second command

### Requirement: `coding-loop/FR-343` - one list of every hold and what lifts it

`mix lagrange.loop holds` SHALL list every hold (spend, priority, staging,
stream, change) with the command that lifts each, one row per hold, and read
only.

#### Scenario: each hold names its lift {#coding-loop/FR-343/S1}
- **GIVEN** a spend hold on a change and a stream hold
- **WHEN** `holds` runs
- **THEN** two rows print, each with its `resume` command, and nothing is written
