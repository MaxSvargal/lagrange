## ADDED Requirements

### Requirement: `coding-loop/FR-1891` - the loop's checks fill the gate host first

The loop's routed task gate (`coding-loop/FR-723`, `coding-loop/FR-729`) and `mix lagrange.focus` (`coding-loop/FR-1660`) SHALL take the decision of `testing/FR-1616`: a remote seat with room runs the check, also when the local estimate is faster, and only an overflow runs here, its route line saying `overflow`. A started run whose connection drops SHALL be sent to the seat once more and run here after a second loss. The coder prompt's `<long_jobs>` block SHALL keep `mix lagrange.focus` and say that it runs on the gate host first and here only on an overflow, when every seat is full.

#### Scenario: a seat with room takes the gate although the idle local seat is faster {#coding-loop/FR-1891/S1}
- **GIVEN** an idle local seat with a 600 s precommit history and a remote seat `check-178` under its ceiling with a 600 s figure and 60 s transport
- **WHEN** the loop checks `precommit`
- **THEN** `check-178` runs it, no gate runs here, and the route line shows the local 600 s and ends `-> check-178`

#### Scenario: a full seat overflows here and says so {#coding-loop/FR-1891/S2}
- **GIVEN** a remote seat at load 50 over its ceiling of 48
- **WHEN** the loop checks `precommit`
- **THEN** the gate runs here, the seat is not called, and the route line ends `-> local (overflow: no seat has room)`

#### Scenario: a lost seat is asked once more, then the gate runs here {#coding-loop/FR-1891/S3}
- **GIVEN** a remote seat with room that starts the run and loses the connection (exit 255) twice, then one that loses it once and then runs it green
- **WHEN** the loop checks `precommit` each time
- **THEN** the first calls the seat twice and runs here with `lost the connection after the run started (exit 255); running here`, and the second is the seat's green run
