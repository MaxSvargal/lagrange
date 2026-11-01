## ADDED Requirements

### Requirement: `testing/FR-928` — test code is not compiled into a release

A package's test code SHALL live outside its `lib` directory, SHALL compile only in test and SHALL still reach a dependent product's test build. A test module SHALL NOT appear in the package's production API snapshot.

#### Scenario: a test module in lib {#testing/FR-928/S1}
- **WHEN** a `lib` file wraps a module in a test-environment check
- **THEN** the gate fails and names the file

#### Scenario: the snapshot {#testing/FR-928/S2}
- **WHEN** the production snapshot is regenerated
- **THEN** it holds no test kit module, and the kit's own listing does

#### Scenario: a dependent product {#testing/FR-928/S3}
- **WHEN** a product's test build uses a package's test kit and its production release is built
- **THEN** the test build finds the kit, and the release holds none of it
