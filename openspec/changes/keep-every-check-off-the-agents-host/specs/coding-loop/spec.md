## ADDED Requirements

### Requirement: `coding-loop/FR-1891` - the loop's checks on an agents-only host go to the gate host only

On an agents-only host (`testing/FR-1616`) with a remote seat, the loop's routed task gate (`coding-loop/FR-723`, `coding-loop/FR-729`) and `mix lagrange.focus` (`coding-loop/FR-1660`) SHALL run on the seat the route decides, also when the local estimate wins. A seat that refuses the run, is busy or is below its floor SHALL be waited on as `testing/FR-1616` says and SHALL never be a reason to run here; a lost connection SHALL be retried at most twice. A run the seat still refuses or loses, or that this host still refuses after the one retry of `coding-loop/FR-824`, SHALL end `environment` with exit 75 and a line naming the seat, and SHALL run nothing here. The coder prompt's `<long_jobs>` block SHALL keep `mix lagrange.focus` and say that on an agents-only host it runs on the gate host only. The default host SHALL keep the choice and the fallbacks of `coding-loop/FR-723` and `coding-loop/FR-1660`.

#### Scenario: the gate goes to the seat when the local estimate wins {#coding-loop/FR-1891/S1}
- **GIVEN** an idle local seat that would finish a precommit first, a remote seat `check-178`, and `GATEHOUSE_CHECKS=gate_host`
- **WHEN** the loop checks `precommit`
- **THEN** the seat runs it, no gate runs here, the log's route line ends `-> check-178 (checks: :gate_host, never local)`, and the route is `place: remote, seat: check-178`

#### Scenario: a refusing seat is waited on and nothing runs here {#coding-loop/FR-1891/S2}
- **GIVEN** the host of S1 and a seat that answers `lagrange-lane-gate: 8 idle cores of 32, below the floor of 10` twice and then runs the gate green
- **WHEN** the loop checks `precommit`, and a coder runs `mix lagrange.focus` against the same answers
- **THEN** the seat is called three times, the check is the seat's green run, no gate or test runs here, and no log line says `running here`

#### Scenario: a lost seat fails loud after two retries {#coding-loop/FR-1891/S3}
- **GIVEN** the host of S1 and a seat that starts the run and loses the connection (exit 255) on every call
- **WHEN** the loop checks `precommit`, and a coder runs `mix lagrange.focus`
- **THEN** the seat is called three times, nothing runs here, the check ends `environment: :unreachable` with exit 75 and a fix naming `check-178` and `2 retries spent`, and focus exits 75

#### Scenario: the default host keeps today's choice {#coding-loop/FR-1891/S4}
- **GIVEN** the seats of S1 with `GATEHOUSE_CHECKS=anywhere`
- **WHEN** the loop checks `precommit`
- **THEN** the gate runs here, the seat is not called, and the route line ends `-> local`
