## ADDED Requirements

### Requirement: `deployment/FR-9344` - each pool user gets an engine of its own

Role `loop_host` SHALL linger the loop owner and each pool user, SHALL give
each pool user a subordinate id range after the owner's that overlaps no
other, and SHALL set up a rootless engine for each pool user as it does for
the owner, so a turn as a pool user finds `/run/user/UID/docker.sock`.

#### Scenario: each pool user gets a range of its own {#deployment/FR-9344/S1}
- **GIVEN** the owner holding a range and two pool users holding none
- **WHEN** the role converges
- **THEN** each pool user gets a range of 65536 after the owner's, in subuid and in subgid

#### Scenario: each loop account lingers {#deployment/FR-9344/S2}
- **GIVEN** the owner and two pool users
- **WHEN** the role converges
- **THEN** `loginctl enable-linger` runs for the owner and each pool user

#### Scenario: each pool user gets the engine setup {#deployment/FR-9344/S3}
- **GIVEN** the role's engine tasks
- **WHEN** they are read
- **THEN** the engine setup runs for each pool user, then for the owner
