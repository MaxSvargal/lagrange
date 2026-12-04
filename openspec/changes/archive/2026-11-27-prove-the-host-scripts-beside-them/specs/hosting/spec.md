## ADDED Requirements

### Requirement: `sandbox/FR-343` - a gateway runs a few launches at once

A gateway SHALL run at most a configured number of sandbox launches at once, each counted from its placement until the sandbox answers or its launch fails. A launch that answers SHALL be counted for no less than the pressure window (ten seconds) from its placement; a failed launch SHALL free its slot at once. A launch past the limit SHALL wait in the capacity queue in arrival order and the person SHALL see their preview as starting, never as a failure. A launch that ends SHALL wake the next waiting one.

#### Scenario: a burst of launches is spread out {#sandbox/FR-343/S1}
- **GIVEN** a limit of two and a gateway with room for five
- **WHEN** five launches start within one second
- **THEN** no more than two are launching at any moment, and all five end up running

#### Scenario: an ended launch lets the next one in {#sandbox/FR-343/S2}
- **GIVEN** a limit of one, one launching and one waiting
- **WHEN** the launching one answers twelve seconds after its placement
- **THEN** the waiting one is placed without waiting for the queue's next poll

#### Scenario: a failed launch frees its slot {#sandbox/FR-343/S3}
- **GIVEN** a limit of one, one launching and one waiting
- **WHEN** the launching one fails
- **THEN** the waiting one launches, and the failed one's preview shows its failure

#### Scenario: a fast launch holds its slot for the pressure window {#sandbox/FR-343/S4}
- **GIVEN** a limit of one, one launching and one waiting
- **WHEN** the launching one answers at 2 seconds
- **THEN** at 4 seconds the waiting one still waits, and it is placed once 10 seconds have passed
