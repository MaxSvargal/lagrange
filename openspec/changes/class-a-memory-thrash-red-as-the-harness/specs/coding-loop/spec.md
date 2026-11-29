## ADDED Requirements

### Requirement: `coding-loop/FR-1590` - a memory-thrash red is classed harness and skips the culprit search

A red train run whose failures are all ExUnit timeouts or `DBConnection` checkout errors, over at least 3 shards and 5 test files, while the seat's memory pressure (`full avg60`) over the run's last 10 minutes was at or over the `harness_pressure` bound (30% when unset), SHALL be classed `harness`. The culprit search SHALL NOT run for it. It SHALL be rerun once after the seat is admitted again, recorded with its failure counts and the pressure reading, and its entries SHALL NOT be held. A run with a failure that is neither a timeout nor a checkout error, or any VM-ceiling halt (status 137 with the ceiling line), SHALL keep its `real` class.

#### Scenario: thrash timeouts over many shards are harness {#coding-loop/FR-1590/S1}
- **GIVEN** a red run with 56 timeout and checkout failures over 19 files in 8 shards and `full avg60` 48%
- **WHEN** the queue classes it
- **THEN** the class is `harness`, no culprit search starts, the entries are not held and one rerun is queued

#### Scenario: the same failures on a calm seat stay real {#coding-loop/FR-1590/S2}
- **GIVEN** the failures of S1 and `full avg60` 2%
- **WHEN** the queue classes the run
- **THEN** the class is `real`

#### Scenario: one assertion failure keeps the red real {#coding-loop/FR-1590/S3}
- **GIVEN** the setting of S1 plus one assertion failure in another file
- **WHEN** the queue classes the run
- **THEN** the class is `real`

#### Scenario: a ceiling halt is never harness {#coding-loop/FR-1590/S4}
- **GIVEN** a halt with status 137 and the ceiling line under pressure 48%
- **WHEN** the queue classes the run
- **THEN** the class is `real`

#### Scenario: a second harness red is held for a person {#coding-loop/FR-1590/S5}
- **GIVEN** the rerun of S1 ending harness again
- **WHEN** the queue judges it
- **THEN** it is held with the evidence and no third run is queued
