## ADDED Requirements

### Requirement: `coding-loop/FR-250` - an undelivered answer waits

The loop SHALL find the program it starts for a coder turn before it
starts it, and a program it cannot find SHALL end the turn as a harness
fault that names the program, never as an agent exit. A harness fault
on the turn that carries a person's answer SHALL leave the run waiting
on its ask, with its kept diff, its session and its branch as they were
before the answer, and with the answer in the run's log. `mix
lagrange.loop answer` SHALL then exit non-zero and say that the answer
was not delivered and that the run still waits.

#### Scenario: the agent CLI is not on PATH {#coding-loop/FR-250/S1}
- **GIVEN** the agent CLI's executable is found nowhere on `PATH`
- **WHEN** a coder turn starts
- **THEN** the turn returns a harness fault naming the executable,
  and no agent exit status

#### Scenario: an answer that cannot start {#coding-loop/FR-250/S2}
- **GIVEN** a run waiting on a person with a kept diff
- **WHEN** a person answers it and the agent CLI cannot be found
- **THEN** the run still waits with the same ask, kept diff and
  session, its branch head is unchanged, its worktree is clean, the
  log holds the answer, and `answer` returns an error saying the
  answer was not delivered

#### Scenario: answering again delivers {#coding-loop/FR-250/S3}
- **GIVEN** the run of S2
- **WHEN** the person answers again with the agent CLI found
- **THEN** the coder resumes the run's session with the kept diff
  restored and the answer in its input

#### Scenario: a rewrite that cannot start {#coding-loop/FR-250/S4}
- **GIVEN** a run waiting on an overflow's ask, a stable part committed
- **WHEN** a person answers `rewrite: REASON` and the agent CLI cannot
  be found
- **THEN** the run still waits on the overflow's ask and its branch
  head is unchanged, so the stable part is not reverted
