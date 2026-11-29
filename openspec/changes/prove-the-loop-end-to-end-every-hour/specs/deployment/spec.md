## ADDED Requirements

### Requirement: `deployment/FR-1673` - the loop_host role runs the hourly canary

When `lagrange_hourly_canary_repo` names a `lagrange_loop_repos` row, the loop_host role SHALL refuse a name no row declares, SHALL seed the row's mirror (created by the role's mirror tasks) with the fixed canary change when it holds no branch, and only then, as the loop owner, and SHALL install a timer that every `lagrange_hourly_canary_every` (default hourly) reopens the change's one task with a commit whose subject is `canary: start` and the UTC time, leaving a round whose task is still open alone. The health pass's service SHALL pass `--slo` always and `--canary CHECKOUT:MIRROR` when the canary is named. An empty name SHALL install no canary.

#### Scenario: an empty mirror is seeded once {#deployment/FR-1673/S1}
- **GIVEN** an empty bare mirror
- **WHEN** the helper seeds it twice
- **THEN** it holds one commit with the canary task ticked, and the second call says it is seeded already

#### Scenario: a round is reopened once {#deployment/FR-1673/S2}
- **GIVEN** a seeded mirror
- **WHEN** the helper starts a round twice
- **THEN** the first call reopens the task with a `canary: start` commit and the second leaves the open round alone

#### Scenario: the health service names the canary {#deployment/FR-1673/S3}
- **GIVEN** the role played with `lagrange_hourly_canary_repo: canary`
- **WHEN** the health pass's service is written
- **THEN** its command ends with `--slo --canary` and the canary's checkout and mirror
