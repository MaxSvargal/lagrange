## ADDED Requirements

### Requirement: `testing/FR-310` — a package brings its own `given:` names

An installed package SHALL add `given:` names for the records it owns
without the product configuring them. Where two packages name the same
record, the package that depends on the other SHALL win, and the product's
own names SHALL win over every package.

#### Scenario: an engine run brings its context {#testing/FR-310/S1}
- **WHEN** a test is tagged `given: [:run]`, or `given: [deployment: :live]` with hosting installed
- **THEN** its context holds the record and each record it hangs off, all of the context's tenant, the deployment in the named state

#### Scenario: the dependent package's project wins {#testing/FR-310/S2}
- **WHEN** hosting and the engine both name `:project` and a test is tagged `given: [:project]`
- **THEN** its project is a hosting project

#### Scenario: the product's name wins {#testing/FR-310/S3}
- **WHEN** the product's config names `:project`
- **THEN** `given: [:project]` builds the product's project
