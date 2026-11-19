## ADDED Requirements

### Requirement: `testing/FR-1354` - a session stops its own heavy run by its id

`mix gatehouse.heavy cancel ID [--note TEXT]` SHALL stop a running run as well as end a queued one (`deployment/FR-393`): the run's command and every process it started SHALL get TERM and, 10 seconds on, KILL, and the cancel SHALL return once the run ended. The run SHALL end with exit 130, and its log and the ending line of `wait` SHALL name the cancelling process's pid, command line and working directory, and the note. Its seat SHALL go to the next queued run. A run that is `ended`, `lost` or `superseded`, and an unknown id, SHALL be refused with exit 2 and left as they are.

#### Scenario: a running run is cancelled by its id {#testing/FR-1354/S1}
- **GIVEN** one seat, run A running a command that started a child process, and run B queued
- **WHEN** `mix gatehouse.heavy cancel A --note "wrong sha"` runs from directory D
- **THEN** it exits 0 after A ended, `wait A` exits 130 and its ending names the cancel's pid, `cancel`, D and `wrong sha`, A's command and its child are gone, and B starts

#### Scenario: an ended run is left as it is {#testing/FR-1354/S2}
- **GIVEN** run A that ended with exit 3
- **WHEN** `mix gatehouse.heavy cancel A` runs
- **THEN** it exits 2 naming `ended`, and A's ticket is unchanged

### Requirement: `testing/FR-1355` - a signalled heavy run ends red and names who sent the signal

A queued run's command SHALL run under a guard process whose arguments hold the command's words, so that a signal sent to the processes whose command line matches the command reaches the guard too. When the guard gets TERM, INT, HUP or QUIT, it SHALL record the signal and the sender's pid, and the sender's command line and working directory when the system still shows that process, and SHALL pass the signal to the command and every process it started. Such a run SHALL end with exit 128 plus the signal's number even when its command exits 0, and its log and the ending line of `wait` SHALL name the signal and the sender. A command that prints the BEAM's `SIGTERM received - shutting down` and exits 0 SHALL end with exit 143 and name `SIGTERM` from an unknown sender. A stop the queue makes itself (a timeout, a cancel, a hang) SHALL be named as that stop, not as a signal.

#### Scenario: a kill by pattern names its sender {#testing/FR-1355/S1}
- **GIVEN** run A holding the seat
- **WHEN** a process whose working directory is D sends TERM to every process whose command line holds A's command, as `pkill -f` does, and stays alive
- **THEN** `wait A` exits 143, and its ending line and A's log name `SIGTERM`, the sender's pid, its command line and D

#### Scenario: a command that exits 0 on the signal is red {#testing/FR-1355/S2}
- **GIVEN** run A whose command exits 0 on TERM
- **WHEN** a process sends TERM to A's guard alone
- **THEN** A's command gets the signal, and `wait A` exits 143 naming the sender's pid

#### Scenario: a BEAM that shut down on TERM is red {#testing/FR-1355/S3}
- **GIVEN** run A whose command prints `SIGTERM received - shutting down` and exits 0, and no signal to A's guard
- **WHEN** A ends
- **THEN** `wait A` exits 143 and its ending names `SIGTERM` from an unknown sender

### Requirement: `testing/FR-1356` - the queue ends a heavy run that hangs

A running run whose command, with every process it started, has printed nothing and used under 1% of one core for the last `hang_minutes` minutes SHALL be stopped as a cancel stops one (`testing/FR-1354`). `hang_minutes` is read from `heavy_run: [hang_minutes: N]` in `.gatehouse.exs` of the run's root when it is enqueued, 30 when absent, and 0 turns the check off. The run SHALL end with exit 124 and `hung` in its ticket, its log and the ending line of `wait` SHALL say that it printed nothing and used no CPU for N minutes, and a `heavy_end` event with `end: hung` SHALL be appended to its root's event file. Its seat SHALL go to the next queued run. A run that prints, uses CPU or starts or ends a process within each span of N minutes SHALL NOT be stopped.

#### Scenario: a silent idle run is ended {#testing/FR-1356/S1}
- **GIVEN** `hang_minutes: 0.05`, run A whose command prints one line and then blocks on a read, and run B queued
- **WHEN** A prints nothing and uses no CPU for 3 seconds
- **THEN** A ends with exit 124, `wait A` says it hung, A's command is gone, a `heavy_end` event with `end: hung` is in the root's event file, and B starts

#### Scenario: a busy or talking run is left alone {#testing/FR-1356/S2}
- **GIVEN** `hang_minutes: 0.05` and three seats, run A whose command uses CPU and prints nothing, run B whose command prints a line every 0.2 seconds, then an idle run C
- **WHEN** C ends as hung
- **THEN** A and B are still running

#### Scenario: the check turned off {#testing/FR-1356/S3}
- **GIVEN** two seats, an idle run A enqueued under `hang_minutes: 0`, then an idle run C enqueued under `hang_minutes: 0.05`
- **WHEN** C ends as hung
- **THEN** A is still running

### Requirement: `testing/FR-1357` - a reach replay leaves no fault behind

`mix gatehouse.reach.replay` (`testing/FR-1298`) SHALL refuse to start, exit non-zero and name the paths when git reports a changed or untracked file in its tree. It SHALL write back each file it put a fault in however its process ends, a raise, a signal or `SIGKILL` included, unless that file no longer holds the fault.

#### Scenario: a dirty tree is refused {#testing/FR-1357/S1}
- **GIVEN** the fixture of `testing/FR-1298/S1` with an uncommitted change to `<fx>/lib/fx/a.ex`
- **WHEN** `mix gatehouse.reach.replay --count 1 --seed 1` runs
- **THEN** it exits non-zero naming `<fx>/lib/fx/a.ex`, runs no test, and the file holds the uncommitted change

#### Scenario: a killed replay restores its fault {#testing/FR-1357/S2}
- **GIVEN** a replay in its own process whose fault is on disk while its test run waits
- **WHEN** that process is killed with `SIGKILL`
- **THEN** the faulted file holds its committed content again and `git status` reports no change
