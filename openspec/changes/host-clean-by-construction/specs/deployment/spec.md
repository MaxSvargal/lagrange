## ADDED Requirements

### Requirement: `deployment/FR-221` — a deploy reads the host's logs before it reports success

After a good cutover, `mix host.deploy` SHALL read the journal of the product's and the platform's units for a settle window from the cutover, and SHALL exit 3 naming each error or warning line and its unit, unless a row of the product's accepted-log table with a reason matches that line. It SHALL print the window it read when it found nothing.

#### Scenario: a warning after cutover {#deployment/FR-221/S1}
- **GIVEN** a release whose sandbox launches log a locale warning
- **WHEN** `mix host.deploy` finishes the cutover and its window
- **THEN** it exits 3, prints the warning and its unit, and warns not to deploy again

#### Scenario: a clean window {#deployment/FR-221/S2}
- **WHEN** the window holds no error or warning line
- **THEN** `mix host.deploy` exits 0 and prints the window's start and end

#### Scenario: an accepted line {#deployment/FR-221/S3}
- **GIVEN** an accepted-log row with a reason that matches one warning
- **WHEN** that warning is the only one in the window
- **THEN** `mix host.deploy` exits 0 and counts the accepted line in its summary

#### Scenario: an accepted row with no reason {#deployment/FR-221/S4}
- **WHEN** an accepted-log row has no reason
- **THEN** `mix host.deploy` refuses before it pushes, naming the row

### Requirement: `deployment/FR-223` — a deploy reads the sandbox records and open alerts before it reports success

At the end of the settle window after a good cutover, `mix host.deploy` SHALL exit 3 when any sandbox record is `failed` with a host cause, when any record is `starting` for longer than the start's hold, or when any operator alert is firing. It SHALL name each count and the command that lists the records or alerts. A record `failed` with a tenant cause SHALL NOT fail the deploy. A host without the hosting extension SHALL report that the sandbox counts were not read.

#### Scenario: a sandbox failed by the host {#deployment/FR-223/S1}
- **GIVEN** a record that moves to `failed` with a host cause during the settle window
- **WHEN** `mix host.deploy` finishes the window
- **THEN** it exits 3, names one failed record and the command that lists it, and warns not to deploy again

#### Scenario: a start past its hold {#deployment/FR-223/S2}
- **GIVEN** a record `starting` for longer than the start's hold at the end of the window
- **WHEN** `mix host.deploy` finishes the window
- **THEN** it exits 3 naming one record starting past the hold

#### Scenario: an open alert {#deployment/FR-223/S3}
- **GIVEN** an operator alert firing at the end of the window
- **WHEN** `mix host.deploy` finishes the window
- **THEN** it exits 3 naming the alert

#### Scenario: a tenant over its cap {#deployment/FR-223/S4}
- **GIVEN** the only failed record failed with a tenant cause, and no alert fires
- **WHEN** `mix host.deploy` finishes the window
- **THEN** it exits 0
