## ADDED Requirements

### Requirement: `coding-loop/FR-824` - a loop gate records where it ran and why, and retries a refusal of its own host once

A routed loop gate (`coding-loop/FR-723`, `coding-loop/FR-729`) whose remote call exits non-zero without the seat's line and without a line from `lagrange-lane-gate` or `gatehouse.remote` SHALL be a local refusal, not the seat's. The gate SHALL then make the worktree ready once (`coding-loop/FR-691`, then `mix deps.compile`) and call the seat once more. A second local refusal SHALL run the gate here with the reason `not ready here: LINE`, LINE being the last line of the call's output. Every `gate_run` event SHALL hold `route` with `place` (`remote` or `local`), `seat` (the seat's name or null) and `reason` (null for a remote run and for a local run with no seats, else the route line's reason or the refusal).

#### Scenario: a missing remote task is retried after the worktree is made ready {#coding-loop/FR-824/S1}
- **GIVEN** a worktree with one remote seat that would finish first, and a remote command that prints `** (Mix) The task "gatehouse.remote" could not be found` and exits 1 on its first call and prints the seat's line and exits 0 on its second
- **WHEN** the loop checks `precommit`
- **THEN** the ready check and `mix deps.compile` ran once between the calls, the check is the seat's green run, and the event's `route` is `place: remote, seat: check-178, reason: null`

#### Scenario: a second local refusal is named, not blamed on the seat {#coding-loop/FR-824/S2}
- **GIVEN** the worktree of S1 and a remote command that prints `lock mismatch: the dependency is out of date` and exits 1 on both calls
- **WHEN** the loop checks `precommit`
- **THEN** the gate runs here, the log holds `route: not ready here: lock mismatch: the dependency is out of date; running here` and no `check-178 refused the run`, and the event's `route` is `place: local, seat: null` with that reason

#### Scenario: a seat's refusal and a kept-local run record their reasons {#coding-loop/FR-824/S3}
- **GIVEN** a worktree with one remote seat, once refusing with `lagrange-lane-gate: 8 idle cores of 32, below the floor of 10` and once losing the route by `not answering`
- **WHEN** the loop checks `prepush` with `route: true` each time
- **THEN** the first event's `route` is `place: local, seat: check-178` with the refusal as reason and no retry ran, and the second is `place: local, seat: null` with `check-178 not answering` as reason
