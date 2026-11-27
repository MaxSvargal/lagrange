## ADDED Requirements

### Requirement: `deployment/FR-1594` - a repository row names the extra packages its host carries

A repository row of the inventory MAY carry `packages: [NAME, ...]`. The host role SHALL install the union of the lists of the rows the host serves, as root, refreshing the package index first and going on with a warning when the refresh fails. A package that cannot be installed SHALL be named in the converge output and SHALL NOT stop the other tasks.

#### Scenario: a row's packages are installed {#deployment/FR-1594/S1}
- **GIVEN** a host serving a row with `packages: [qpdf, poppler-utils]` and another row with `packages: [qpdf]`
- **WHEN** the role renders its package task
- **THEN** one task installs `qpdf` and `poppler-utils` once

#### Scenario: no list installs nothing extra {#deployment/FR-1594/S2}
- **GIVEN** rows without `packages`
- **WHEN** the role renders
- **THEN** no extra package task is rendered

#### Scenario: a missing package is named {#deployment/FR-1594/S3}
- **GIVEN** a listed package the host's index does not hold
- **WHEN** the task runs
- **THEN** the output names the package and the play goes on

### Requirement: `deployment/FR-1595` - the lane gate runs a row's measurement and prints one line

`lagrange-lane-gate REPO measure:NAME` SHALL run the command the row declares under `measures:` for NAME after the prepare line and print one line holding the host, the UTC date, the tool versions the row names and the command's output. It SHALL write no verdict. A NAME the row does not declare SHALL be refused before a seat is taken, with the names the row declares.

#### Scenario: a measurement prints its line {#deployment/FR-1595/S1}
- **GIVEN** a row declaring `print` with a command and two version commands
- **WHEN** `measure:print` runs
- **THEN** one line holds the host, the date, both versions and the output, and no verdict file is written

#### Scenario: an undeclared name is refused {#deployment/FR-1595/S2}
- **GIVEN** a row declaring `print`
- **WHEN** `measure:other` runs
- **THEN** the gate refuses before a seat is taken and names `print`
