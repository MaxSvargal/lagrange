## ADDED Requirements

### Requirement: `coding-loop/FR-733` - a watch runs no more deliveries at once than its profile's answers

At each tick the watch SHALL start a delivery only while fewer than
the host profile's `answers` of its own deliveries are live, 4 where
the profile sets none. A delivery it does not start SHALL stay due and
start at a later tick, in the order the answers were given. The watch
SHALL count a delivery live while its unit runs, whatever its run's
state. `status` SHALL name the deliveries that wait for a share as
`N answers wait for a delivery slot`.

#### Scenario: a burst of answers runs in shares {#coding-loop/FR-733/S1}
- **GIVEN** a profile with `answers: 2` and five waiting runs whose asks were decided in one minute
- **WHEN** the watch ticks while no delivery runs, and again after one delivery ends
- **THEN** the first tick starts two deliveries, the oldest answers first, and `status` says 3 answers wait; the second tick starts one more

#### Scenario: a profile without answers runs four {#coding-loop/FR-733/S2}
- **GIVEN** a profile with no `answers` and six decided asks
- **WHEN** the watch ticks
- **THEN** four deliveries start and two stay due
