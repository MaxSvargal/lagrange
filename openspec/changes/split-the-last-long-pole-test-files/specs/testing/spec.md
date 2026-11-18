## ADDED Requirements

### Requirement: `testing/FR-1365` - a long-pole test file splits into parts that keep every test

When Lagrange splits a long test file into parts so that the push gate can run them as separate items, each part SHALL be its own test file and module in the original's directory, SHALL keep the original's async flag and, when sync, its stated sync reason, and SHALL name what it protects. The parts together SHALL hold every test of the original under the same test name, and no test SHALL appear in two parts.

#### Scenario: the parts hold every test once {#testing/FR-1365/S1}
- **GIVEN** the commit gate test file of the gatehouse package, split into three parts
- **WHEN** a check reads the test names of the parts
- **THEN** they are the six names of the original file, each in exactly one part

#### Scenario: each part is its own item {#testing/FR-1365/S2}
- **GIVEN** the split files of this change
- **WHEN** the push gate's lane planner lists the items of their directory with recorded times above the small-item floor
- **THEN** each part is a separate item, and the original file is not in the list

#### Scenario: a sync part keeps its reason {#testing/FR-1365/S3}
- **GIVEN** the host probe loop test file, which is sync because the task reads its declaration from the working directory
- **WHEN** it is split
- **THEN** each part is `async: false` with the same sync reason comment, and a part with no `File.cd` stays sync only if it says why
