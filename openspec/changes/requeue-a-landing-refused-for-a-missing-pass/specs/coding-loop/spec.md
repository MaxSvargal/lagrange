## ADDED Requirements

### Requirement: `coding-loop/FR-10308` - a landing carries its pass, and a push refused for a missing pass is requeued

When the lander's merge M has the tree its grade passed, it SHALL record M and
that tree as a `precommit` pass in the base checkout's ledger before any push.
A land grade that is the harness's (`coding-loop/FR-10177`) SHALL requeue the
change; a red one stays the change's repair. A landing push refused only
because the pushed commit has no recorded pass, or one killed at its time
limit with the remote's base unmoved, SHALL requeue the change with
the watch's backoff and one `harness:` item, and SHALL record no
`finish_parked`. On each tick the watch SHALL requeue, once per change, a
finish parked on a landing failure whose reason names a missing recorded pass.

#### Scenario: the pass is recorded before the push {#coding-loop/FR-10308/S1}
- **GIVEN** a trunk pre-push that refuses a head with no `precommit` row in the pushing checkout's ledger
- **WHEN** a change lands with a push
- **THEN** the push goes through and `precommit` has a recorded pass on M

#### Scenario: a harness land grade {#coding-loop/FR-10308/S2}
- **GIVEN** a land grade that exits 75 naming no step and no finding
- **WHEN** the change lands
- **THEN** the landing ends as a harness verdict and the base is unchanged

#### Scenario: a push refused for a missing pass {#coding-loop/FR-10308/S3}
- **GIVEN** a trunk pre-push that refuses every head with "precommit has no recorded pass on SHA"
- **WHEN** a finished change lands
- **THEN** the loop waits with one `finish_requeued` marked `landing: no_pass` and no `finish_parked`

#### Scenario: a push killed at its time limit {#coding-loop/FR-10308/S5}
- **GIVEN** a landing push whose git call is killed at its time limit, origin's base unmoved
- **WHEN** a finished change lands
- **THEN** the loop waits with one `finish_requeued` marked `landing: push_timeout` and no `finish_parked`

#### Scenario: an old park is requeued once {#coding-loop/FR-10308/S4}
- **GIVEN** an open `finish:C:land:OLD` question "the landing failed: ... has no recorded pass ..." of a parked loop
- **WHEN** the watch ticks, the change parks the same way again, and the watch sweeps again
- **THEN** the first question is closed and the change requeued and started after the backoff; the second stays open
