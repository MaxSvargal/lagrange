## ADDED Requirements

### Requirement: `coding-loop/FR-2063` - every inbox line leads with the id to act on

Each line `mix lagrange.loop inbox` prints SHALL start with the short id that acts on it: the run's id, which `answer` takes, for an ask of a run, else the item's id, which `decide` takes. A loop id SHALL appear only after the label `loop`.

#### Scenario: an ask line's first field answers the run {#coding-loop/FR-2063/S1}
- **GIVEN** one waiting run with an ask, and its loop of another id
- **WHEN** `mix lagrange.loop inbox` runs and `mix lagrange.loop answer FIRST_FIELD "go on"` runs with the first field of its line
- **THEN** the answer is recorded on that run, and the loop id appears on no line except after `loop`

### Requirement: `coding-loop/FR-2064` - the watch's blockers are never cut

The watch SHALL write one journal line per waiting change naming every blocker, and SHALL split a line longer than the journal's line limit at a blocker boundary into continuation lines that together name every blocker.

#### Scenario: forty blockers all reach the journal {#coding-loop/FR-2064/S1}
- **GIVEN** a waiting change blocked by forty changes whose names together pass the line limit
- **WHEN** a watch tick logs the waiting changes
- **THEN** every line is under the limit, and the lines of that change name all forty blockers

### Requirement: `coding-loop/FR-2065` - `resume` takes a reason

Every form of `mix lagrange.loop resume` SHALL accept `--reason TEXT` and record it on the hold's lift, and `status` SHALL print it beside the lift.

#### Scenario: a change resumed with a reason shows it {#coding-loop/FR-2065/S1}
- **GIVEN** a change held by `pause --change C`
- **WHEN** `mix lagrange.loop resume --change C --reason "host moved to 178"` runs, then `status`
- **THEN** the hold is lifted and `status` shows the lift with "host moved to 178"
