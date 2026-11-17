## ADDED Requirements

### Requirement: `testing/FR-1358` - a gate-tier test is decided by work, not by the host's speed

A test the gates run SHALL NOT decide its verdict by a wall-clock reading
or a memory sample held against a fixed upper bound. It SHALL prove its
claim by work counted in the run (calls, connections, sleeps through an
injected seam, rows, outcomes), by the order of two events, by a stamp
checked between two readings the test takes before and after the action,
or by a cost net of the same action measured in the same run. A ceiling
that only ends a hung run, and a lower bound on a measured time, MAY
stay. A time that a scenario states SHALL be asserted in a `:benchmark`
test beside the gate-tier test that proves the same scenario by work.

#### Scenario: a preflight red is proved by the work it skipped {#testing/FR-1358/S1}
- **GIVEN** `gate_preflight_test.exs` and busy-loop processes at three times the core count
- **WHEN** it runs 20 times with one seed
- **THEN** it passes every run, and it fails on a preflight that starts the step it guards before it reports the missing input

#### Scenario: a stamp is checked between two readings {#testing/FR-1358/S2}
- **GIVEN** `chat_test.exs` and the same load
- **WHEN** it runs 20 times with one seed
- **THEN** it passes every run, and it fails when the turn's stamp is set two hours ahead instead of one

#### Scenario: a client cost is net of a same-run baseline {#testing/FR-1358/S3}
- **GIVEN** the `rpc` test of `slot_rpc_test.exs` and the same load
- **WHEN** it runs 20 times with one seed
- **THEN** it passes every run, and it fails when the client is started with the slot's node flags

#### Scenario: a stated time stays on the benchmark tier {#testing/FR-1358/S4}
- **GIVEN** `rehearse_preflight_test.exs`
- **WHEN** the gate tier runs it
- **THEN** its untagged tests assert that no loop request was sent, and the one-second bound is asserted only by a test tagged `:benchmark`
