## ADDED Requirements

### Requirement: `testing/FR-1565` - a time budget judges only samples taken at a known low load

Each duration sample the test store keeps SHALL record the load factor of the run that took it, as `LagrangeTestKit.Load` reads it (load per logical CPU, 1 to 8), or none when the run read none. The `time_budget` step SHALL judge a file's median over its samples with a factor of at most 1.5 only; a sample with no factor SHALL count as unknown. A file without such a sample SHALL NOT be reported over budget, and the step SHALL print one line with the number of such files.

#### Scenario: samples of a loaded run are not judged {#testing/FR-1565/S1}
- **GIVEN** a file with a 2000 ms budget and five samples of 2900 ms, each at a factor of 3
- **WHEN** the `time_budget` step judges the store
- **THEN** the file is not reported over budget and the step's line counts one file without a low-load sample

#### Scenario: a slow file at low load is reported {#testing/FR-1565/S2}
- **GIVEN** a file with a 2000 ms budget and three samples of 2900 ms at a factor of 1.2
- **WHEN** the `time_budget` step judges the store
- **THEN** the file is reported over budget with its median of 2900 ms

#### Scenario: a sample without a factor counts as unknown {#testing/FR-1565/S3}
- **GIVEN** a file with a 2000 ms budget and samples recorded before factors were kept
- **WHEN** the `time_budget` step judges the store
- **THEN** the file is not reported and is counted as without a low-load sample
