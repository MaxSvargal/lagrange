## ADDED Requirements

### Requirement: `testing/FR-1580` - the duration store writes only samples of a known shape

`Gatehouse.Tests.Store.record_duration/4` SHALL write a sample only when it is an integer (every tier other than `:tests` and `:prediction`), a map of integer times (`:tests`) or a triple of integers (`:prediction`), each bare or as `{:at_load, value, factor}` with a positive number `factor`. For any other sample it SHALL return `:skipped`, write nothing and count the skip for its tier.

#### Scenario: a float is refused {#testing/FR-1580/S1}
- **GIVEN** a store and a sample `1.5` of the `:plain` tier
- **WHEN** it is recorded
- **THEN** the call returns `:skipped` and the row is unchanged

#### Scenario: a factored map is kept {#testing/FR-1580/S2}
- **GIVEN** a `:tests` sample `{:at_load, %{"t" => 13748}, 1.0}`
- **WHEN** it is recorded and read
- **THEN** it is stored and read as 13748

#### Scenario: a bad factor is refused {#testing/FR-1580/S3}
- **GIVEN** a sample `{:at_load, 900, 0}`
- **WHEN** it is recorded
- **THEN** the call returns `:skipped` and the skip count of the tier is 1
