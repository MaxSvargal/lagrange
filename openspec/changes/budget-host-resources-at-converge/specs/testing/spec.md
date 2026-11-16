## ADDED Requirements

### Requirement: `testing/FR-1252` - the heavy-run queue admits a run only when its need fits

A queued heavy run SHALL carry a need of memory and connections, from
`enqueue --need` or else the host's budget file. The queue SHALL start the
run at the head of the queue only when a seat is free and the live free
memory and connections, each less its reserve, cover that need. Otherwise
the run SHALL stay at the head, no later run SHALL pass it, and `status`
SHALL name the short resource, the need and the free amount. With no
budget file and no `--need`, admission SHALL be by seat alone.

#### Scenario: a free seat and too few connections {#testing/FR-1252/S1}
- **GIVEN** one free seat, a queued run that needs 16 connections and a probe reporting 6 free
- **WHEN** the queue admits
- **THEN** the run stays queued, `status` names connections, 16 needed and 6 free, and it starts once the probe reports 16

#### Scenario: no run passes a waiting head {#testing/FR-1252/S2}
- **GIVEN** a head run that needs 14 GiB with 8 GiB free, and a run behind it that needs 2 GiB
- **WHEN** a seat frees
- **THEN** neither starts until 14 GiB are free, and then the head starts first

### Requirement: `testing/FR-1253` - a preflight short of a resource waits until its deadline

`mix lagrange.db.preflight --need N --deadline MIN` SHALL wait until N
connections are free on the repository's server or the deadline passes,
and SHALL then fail naming the need, the free count and the sessions
holding the server grouped by `application_name`. It SHALL NOT fail at
once on a shortage. Without `--need` it SHALL keep its one-connection
check.

#### Scenario: connections free before the deadline {#testing/FR-1253/S1}
- **GIVEN** a probe reporting 6 free connections, then 20 after two polls
- **WHEN** the preflight runs with `--need 16 --deadline 1`
- **THEN** it exits 0 after the third poll

#### Scenario: the deadline passes {#testing/FR-1253/S2}
- **GIVEN** a probe that keeps reporting 6 free, with 340 sessions named `lagrange-loop:run:...` and 10 unnamed
- **WHEN** the preflight runs with `--need 16` and a deadline that passes
- **THEN** it exits non-zero naming 16 needed, 6 free, and the holders `lagrange-loop:run` 340 and unnamed 10
