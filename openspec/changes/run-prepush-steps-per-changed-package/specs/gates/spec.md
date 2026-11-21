## ADDED Requirements

### Requirement: `gates/FR-074` - package-wide prepush steps run only for packages whose closure changed

`boundary.packages`, `packages_compile_alone` and `sobelow` SHALL key each package's result by the hash of the package and its dependencies, and a prepush SHALL run them only for packages whose closure hash has no green result.

#### Scenario: a one-package diff runs one closure {#gates/FR-074/S1}
- **GIVEN** a diff that touches one package and green results for all other closures
- **WHEN** the prepush plan is built
- **THEN** the three steps list that package and its dependents only

### Requirement: `gates/FR-075` - a daily full run guards the closure keys

The three steps SHALL run for every package once a day on main. A package whose result disagrees with the stored result SHALL be recorded as a key defect.

#### Scenario: a skipped package that is red is found {#gates/FR-075/S1}
- **GIVEN** a stored green for a closure whose full run is red
- **WHEN** the daily full run executes
- **THEN** a key defect is recorded naming the package

### Requirement: `gates/FR-076` - a `sobelow` environment failure is an environment red

A `sobelow` run that fails because it needs the network or a writable home SHALL be classed as an environment red and SHALL NOT be reported as a finding.

#### Scenario: no network is an environment red {#gates/FR-076/S1}
- **GIVEN** a host where `sobelow` cannot reach the network it needs
- **WHEN** the step runs
- **THEN** the verdict is an environment red with the cause named
