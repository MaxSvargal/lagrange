## ADDED Requirements

### Requirement: `gates/FR-080` - another package records and reads heavy runs through public functions

`Gatehouse.HeavyRun` SHALL offer `record_run/3`, which writes a run's duration row under the heavy queue's lock, `view/1`, which returns the queue's tickets, the seat history and the seat name, `aged/1`, `proof_holder/0` and `ticket_kind/1`. A package other than `gatehouse` SHALL NOT call `Gatehouse.HeavyRun.Queue`, `Gatehouse.HeavyRun.Queue.Tickets` or `Gatehouse.HeavyRun.Records`.

#### Scenario: a run's duration is recorded under the lock {#gates/FR-080/S1}
- **GIVEN** a heavy state directory with no seat history
- **WHEN** `Gatehouse.HeavyRun.record_run("mix prepush", 12.5, 0)` runs while another process holds the queue lock
- **THEN** it waits for the lock, then the seat history holds one `mix prepush` row of 12.5 s with status 0

#### Scenario: the view holds the queue {#gates/FR-080/S2}
- **GIVEN** a queue directory with one queued and one running ticket and one history row
- **WHEN** `Gatehouse.HeavyRun.view(root)` runs
- **THEN** it returns both tickets, the row and the seat name `Seat.name/1` gives for `root`

#### Scenario: the loop reports through the view {#gates/FR-080/S3}
- **GIVEN** the queue of S2
- **WHEN** the loop's state report is built with no `:tickets`, `:seat` or `:host` option
- **THEN** it shows the same queue lines as it does today, and `git grep` finds no `HeavyRun.Queue`, `Queue.Tickets` or `HeavyRun.Records` in `packages/lagrange_loop/lib`
