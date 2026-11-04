## ADDED Requirements

### Requirement: `deployment/FR-224` — a degraded deploy raises an operator alert

The host's alert check SHALL fire one operator alert while the last row of the product's `deploys.log` reads `degraded`, naming the row's sha and time and the unit whose journal holds the cause. A later row that does not read `degraded` SHALL resolve it. The alert SHALL fire whether the cutover's probe or the gateway step wrote the outcome.

#### Scenario: a gateway that failed its probe {#deployment/FR-224/S1}
- **GIVEN** a gateway step that stopped a gateway after a failed probe and wrote `degraded`, while the platform's own launch passes
- **WHEN** the next minute's check runs
- **THEN** a `deploy.degraded` alert fires naming the row's sha and `journalctl -u ex-sandbox-gateway.service`

#### Scenario: a cutover with no sandbox launch {#deployment/FR-224/S2}
- **GIVEN** a cutover whose probe failed in both slots and wrote `degraded`
- **WHEN** the next minute's check runs
- **THEN** a `deploy.degraded` alert fires naming the row's sha and the probe unit

#### Scenario: a good deploy after a degraded one {#deployment/FR-224/S3}
- **GIVEN** a firing `deploy.degraded` alert
- **WHEN** a later deploy appends a row reading `ok`
- **THEN** the next check resolves the alert

#### Scenario: no degraded row {#deployment/FR-224/S4}
- **WHEN** the last row of `deploys.log` reads `ok`, `failed` or `gateway`
- **THEN** no `deploy.degraded` alert fires

### Requirement: `deployment/FR-225` — a gateway switch moves the platform's running sandboxes to it

After a gateway switch whose probe passed, the step SHALL have the serving release move each running sandbox it launched without the gateway to the new gateway, without a platform deploy. The step SHALL report how many of how many moved. A sandbox that has not moved within the relaunch window SHALL leave the step's outcome `degraded` and SHALL be named. A switch whose probe failed SHALL move nothing.

#### Scenario: a switch from the platform's own launcher {#deployment/FR-225/S1}
- **GIVEN** a stopped gateway and three running sandboxes the platform launched itself
- **WHEN** the gateway step switches to a gateway that passes its probe
- **THEN** all three run through the gateway, the step reports `moved 3 of 3`, and no release slot restarted

#### Scenario: a sandbox that does not move {#deployment/FR-225/S2}
- **GIVEN** three platform-launched sandboxes, one of whose starts fails under the gateway
- **WHEN** the gateway step finishes its relaunch window
- **THEN** it reports `moved 2 of 3`, names the third, and the outcome is `degraded`

#### Scenario: a failed probe moves nothing {#deployment/FR-225/S3}
- **GIVEN** a gateway whose probe sandbox fails to start
- **WHEN** the gateway step runs
- **THEN** no sandbox is stopped or relaunched
