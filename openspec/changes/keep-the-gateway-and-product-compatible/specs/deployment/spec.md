## ADDED Requirements

### Requirement: `deployment/FR-222` - a cutover waits for a gateway that speaks the release's wire version

The build SHALL record the gateway wire version of the product release it builds and the versions of the gateway release it builds. Before activate or rollback switches a slot while the gateway unit is active, the deploy SHALL compare the release's version with the running gateway's. When the gateway does not speak it, the deploy SHALL switch nothing and SHALL exit naming both versions and the gateway step. The platform's gateway step (`mix host.gateway`) SHALL NOT restart onto a gateway that does not speak the serving release's version. A release that records no version SHALL be read as speaking versions 2 and 1.

#### Scenario: a release ahead of the gateway {#deployment/FR-222/S1}
- **GIVEN** a running gateway that speaks versions 2 and 1
- **WHEN** the deploy activates a release of version 3
- **THEN** no slot is started or switched, the exit is nonzero, and the message names 3, the gateway's 2 and 1, and the gateway step

#### Scenario: a gateway one version ahead {#deployment/FR-222/S2}
- **GIVEN** a running gateway that speaks versions 3 and 2, and a serving release of version 2
- **WHEN** the deploy activates a release of version 3, and then rolls back
- **THEN** both switch as they do without a gateway

#### Scenario: a gateway that drops the serving release {#deployment/FR-222/S3}
- **GIVEN** a serving release of version 2
- **WHEN** the gateway step is asked to switch to a gateway that speaks versions 4 and 3
- **THEN** it refuses before it restarts the gateway, naming both, and the running gateway is unchanged

#### Scenario: no gateway running {#deployment/FR-222/S4}
- **GIVEN** a host whose gateway unit is inactive
- **WHEN** the deploy activates a release of any version
- **THEN** it compares nothing and switches as it does without a gateway
