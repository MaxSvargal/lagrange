## ADDED Requirements

### Requirement: `testing/FR-312` — a package test runs the shipped fixture product

The engine's test kit SHALL ship one neutral pipeline, and a registry naming
it alone, that a package test runs when the package has no pipeline of its
own. Its routes SHALL include one that starts at the first role, one that
starts at a later role and one parked, and a run built from the pipeline's
name SHALL start on its first unparked route.

#### Scenario: the fixture's routes start where they say {#testing/FR-312/S1}
- **WHEN** a test reads the fixture product's routes
- **THEN** one starts at the first role, one at a later role, and one is parked with a reason and starts no stage

#### Scenario: a run starts on an unparked route {#testing/FR-312/S2}
- **WHEN** a test builds a run on a named route, or on the pipeline's name
- **THEN** the run starts at that route's stage, or on the pipeline's first unparked route

#### Scenario: a package with no pipeline runs the fixture {#testing/FR-312/S3}
- **WHEN** a hosting test tagged `given: [:deployment, :run]` runs
- **THEN** the run is on the fixture product's first route and shares the deployment's project
