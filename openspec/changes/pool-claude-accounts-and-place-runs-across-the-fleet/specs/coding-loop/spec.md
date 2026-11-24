## ADDED Requirements

### Requirement: `coding-loop/FR-843` - a run is placed by filters and one score with hysteresis

For a new run, the watch SHALL drop, naming the reason, each fleet host that does not hold the product, lists it in `never:`, lacks a capability the product's settings require, has free disk below the readiness floor plus the product's measured worktree size, has no account signed in and not held, or whose admission refuses. Of the rest it SHALL take the host with the lowest projected load per core (five-minute load plus one run's measured cores, over cores); among hosts within 0.25 per core of the lowest it SHALL prefer one with a warm slot of the run's lock key, then the loop host. A host dropped as refused or over its ceiling SHALL stay dropped for 10 min. The run log SHALL hold one placement line with every host's figure or reason.

#### Scenario: the lower host wins and the line says why {#coding-loop/FR-843/S1}
- **GIVEN** the loop host at five-minute load 70 on 16 cores and `h2` at 20 on 32 cores, both holding the product and an account, and a run measured at 2 cores
- **WHEN** the watch places the run
- **THEN** it is placed on `h2` and the line reads both projected figures, 4.5 and 0.69

#### Scenario: a warm slot breaks a near tie {#coding-loop/FR-843/S2}
- **GIVEN** the loop host at 0.80 per core projected with a warm slot of the run's lock key and `h2` at 0.70 without one
- **WHEN** the watch places the run
- **THEN** it is placed on the loop host

#### Scenario: a refused host stays dropped for 10 min {#coding-loop/FR-843/S3}
- **GIVEN** `h2` refused a run at 12:00 and reads load 1 at 12:05
- **WHEN** the watch places a run at 12:05 and at 12:11
- **THEN** the 12:05 placement drops `h2` as refused at 12:00, and the 12:11 placement considers it
