## ADDED Requirements

### Requirement: `deployment/FR-2626` - a serve unit with no release waits instead of crash-looping

A serving row's unit SHALL start only when its release binary under
`current` is executable, and SHALL stop restarting after 5 starts in 600
seconds. `lagrange-serve` SHALL clear the unit's failed state before each
restart it makes.

#### Scenario: the unit names its condition and its limit {#deployment/FR-2626/S1}
- **GIVEN** a serving row
- **WHEN** the role writes its unit
- **THEN** the `[Unit]` section holds
  `ConditionFileIsExecutable=SERVE_ROOT/current/bin/RELEASE`,
  `StartLimitIntervalSec=600` and `StartLimitBurst=5`, and the service still
  restarts on failure

#### Scenario: an install clears the failed state before the restart {#deployment/FR-2626/S2}
- **GIVEN** a serving row whose unit its start limit stopped
- **WHEN** `lagrange-serve` installs a release that answers
- **THEN** it runs `systemctl reset-failed UNIT`, then `systemctl restart UNIT`

### Requirement: `deployment/FR-2627` - a shared client key belongs to an account that never uses it

The loop host role SHALL install each client key the loop group shares (the
fleet key, the check-host key, an installed forward key) as `0640` with the
loop group, owned by a system account that has no login shell and no home and
runs no ssh, and SHALL put the mirror owner in the loop group, so no account
that uses one is refused it as an unprotected private key.

#### Scenario: no user of a shared key owns it {#deployment/FR-2627/S1}
- **GIVEN** the role's key tasks and defaults, and a `0640` key its own user
  owns, which `ssh-keygen -y` refuses as unprotected
- **WHEN** the tasks are read
- **THEN** each shared key task sets the key owner, the loop group and
  `0640`; the key owner is neither root, the mirror owner nor the loop owner
  and is created as a `nologin` system account; and the mirror owner is
  appended to the loop group
