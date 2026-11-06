## ADDED Requirements

### Requirement: `engine/FR-570` - a durable listener's job acts only for a member of its tenant

A durable listener's job that runs under a tenant SHALL run its action
with the stored actor only while that actor is a member of the job's
tenant. A stored actor that names no tenant SHALL be checked against
the job's tenant as well. When the check fails, the job SHALL be
cancelled with the reason `:actor_unavailable`, its action SHALL NOT
run, and the cancellation SHALL be logged with the job's id and tenant
and without the user's personal data. A job that runs without a tenant
SHALL load its stored actor as before.

#### Scenario: a member who left before the job ran {#engine/FR-570/S1}
- **GIVEN** a durable listener job stored for user U, emitted by an action U ran in tenant T
- **WHEN** U's membership of T is withdrawn and the job then runs
- **THEN** the job is cancelled with `:actor_unavailable`, its action did not run, and no row of T changed

#### Scenario: a member still in the tenant {#engine/FR-570/S2}
- **GIVEN** a durable listener job stored for user U in tenant T, and U is a member of T
- **WHEN** the job runs
- **THEN** its action runs with U as the actor and T as the tenant

#### Scenario: a job stored without a tenant {#engine/FR-570/S3}
- **GIVEN** a stored actor map holding only U's resource and id, on a job of tenant T where U holds no membership
- **WHEN** the job runs
- **THEN** it is cancelled with `:actor_unavailable` and its action did not run

### Requirement: `engine/FR-571` - a run its actor left lists the work it left done, and a member can undo it

When a run fails with `:actor_unavailable` after steps that declare a
compensation finished, the run's failure detail SHALL list each such
step under `compensation_pending`, newest first, and SHALL NOT run
those compensations. The engine SHALL offer a call that takes the run
and an actor. The call SHALL refuse unless the actor is a member of the
run's tenant whom the run's policies permit. Otherwise it SHALL run the
pending compensations as that actor, in the order a failed run
compensates, and record each result in the detail. A second call on the
same run SHALL find nothing pending and change nothing.

#### Scenario: the failure names what stays done {#engine/FR-571/S1}
- **GIVEN** a flow whose step `reserve` declares a compensation and finished, and whose next step `charge` has not started
- **WHEN** the run's actor loses its membership and the run fails with `:actor_unavailable`
- **THEN** the failure detail lists `reserve` under `compensation_pending`, and `reserve`'s compensation has not run

#### Scenario: a member undoes it once {#engine/FR-571/S2}
- **GIVEN** the failed run of S1
- **WHEN** a member of the run's tenant whom the policies permit calls the compensation twice
- **THEN** `reserve`'s compensation ran once, as that member, the detail lists it as compensated, and the second call changed nothing

#### Scenario: a stranger cannot undo it {#engine/FR-571/S3}
- **GIVEN** the failed run of S1
- **WHEN** a user who is not a member of the run's tenant calls the compensation
- **THEN** it is refused and no compensation ran
