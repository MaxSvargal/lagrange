## ADDED Requirements

### Requirement: `deployment/FR-384` - the package dump runs only when a package moves up

The pre-change dump of `deployment/FR-373` SHALL run only when at least one
of the PostgreSQL server, client or vector packages is not installed or is
installed at a version that `dpkg --compare-versions` sorts lower than its
pin. A package installed at its pin or at a higher version SHALL NOT start
a dump, and a converge in which no package is absent or lower SHALL report
the dump step as not changed and write no file. The pin SHALL be a floor:
the install task SHALL leave a package installed at a higher version in
place, never downgrading it, and the read-back SHALL accept an installed
version equal to or higher than the pin.

#### Scenario: a newer installed build writes no dump {#deployment/FR-384/S1}
- **GIVEN** every PostgreSQL package installed at a version higher than its pin and one running cluster
- **WHEN** the converge runs twice
- **THEN** no dump file exists and the dump step reports no change in either run

#### Scenario: a lower or absent package still dumps once {#deployment/FR-384/S2}
- **GIVEN** one package installed lower than its pin, or not installed
- **WHEN** the converge runs
- **THEN** each running cluster has one dump before the install task, as in `deployment/FR-373/S1`

#### Scenario: a newer installed build is kept and passes the read-back {#deployment/FR-384/S3}
- **GIVEN** the PostgreSQL server package installed at a version higher than its pin
- **WHEN** the converge runs
- **THEN** the installed version is unchanged, the read-back passes and the converge reports no failed task
