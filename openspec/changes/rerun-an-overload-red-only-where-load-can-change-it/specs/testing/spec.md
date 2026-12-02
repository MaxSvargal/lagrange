## ADDED Requirements

### Requirement: `testing/FR-1422` - an overload rerun of the suites step reruns only what load can change

When a gate's suites step ends failed at or over its seat's ceiling and any of its failed tests failed alone (`testing/FR-1006`), the step SHALL be failed at once without the rerun of `testing/FR-1349` and without a wait for a seat, and its report SHALL name each test that failed alone and that the step was not rerun because of them. Otherwise the rerun of `testing/FR-1349` SHALL run only the test files the first run did not pass, the files of its failed items and of the items it did not start, on the same tree, and SHALL report those files with its outcome. A step whose rerun, taken as long as its first run, cannot end before the rerun time `GATEHOUSE_RERUNS_UNTIL` (`deployment/FR-1679`) SHALL NOT be rerun: it SHALL stay failed with a line saying it was not rerun and why, so the gate ends on the step's red and not on its wall stop.

#### Scenario: a red proven alone is not rerun {#testing/FR-1422/S1}
- **GIVEN** a prepush whose suites step fails at a highest load of 52 against ceiling 21, with one test that failed alone, and a remote seat at load 6 against 24
- **WHEN** the step ends
- **THEN** no rerun or wait starts, no ssh call names the suites step, no `step_overload` event is written, and the step is failed with a line naming the test, that it failed alone and that the step was not rerun

#### Scenario: a timed-out item reruns alone {#testing/FR-1422/S2}
- **GIVEN** a prepush whose suites step ran 12 items over 40 test files and failed at a highest load of 52 against ceiling 21 because one item of 3 files timed out, with no test that failed alone
- **WHEN** the step ends
- **THEN** the rerun runs those 3 files and no other, passes, and the step is reported `ENVIRONMENT (overload)` naming the 3 files

#### Scenario: a red rerun names what it ran {#testing/FR-1422/S3}
- **GIVEN** the prepush of S2 whose rerun fails again
- **WHEN** the rerun ends
- **THEN** the step is failed with both outputs and the 3 files the rerun ran, and the gate fails

#### Scenario: a rerun that cannot end before the rerun time is not started {#testing/FR-1422/S4}
- **GIVEN** a precommit whose `precommit` step failed after 2857 s at load 26.98 against ceiling 24, with `GATEHOUSE_RERUNS_UNTIL` 143 s ahead
- **WHEN** the step ends
- **THEN** no rerun starts, and the step is failed with its own message and a line that a rerun of 2857 s cannot end before the rerun time
