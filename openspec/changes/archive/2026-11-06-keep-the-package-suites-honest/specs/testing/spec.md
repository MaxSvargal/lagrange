## ADDED Requirements

### Requirement: `testing/FR-1025` - test files compile with warnings as errors

Every lane of the gate that runs a package's tests SHALL compile that
package's test files with warnings treated as errors. A warning in a
test file or a test support file SHALL fail the lane, naming the file
and the line. A package whose test files compile without a warning
SHALL pass this check unchanged.

#### Scenario: an unused default in a test helper {#testing/FR-1025/S1}
- **GIVEN** a package test file whose private helper declares a default argument no caller omits
- **WHEN** the gate's lane runs that package's tests
- **THEN** the lane fails naming the file, the line and the unused default

#### Scenario: a clean suite {#testing/FR-1025/S2}
- **GIVEN** a package whose test files compile without a warning
- **WHEN** the gate's lane runs its tests
- **THEN** the lane's result is the tests' result alone
