## ADDED Requirements

### Requirement: `deployment/FR-1671` - the loop_host role installs the nightly agent-waste pass

The loop_host role SHALL install, with no hand step, a daily `lagrange-waste` timer and a oneshot service that runs `mix lagrange.loop metrics --waste --scan HOMEROOT --accounts ACCOUNTS --drafts DIR` as the steward in its checkout, and an `ExecStartPre=+` script that grants the steward execute on each loop account's home and `.claude` and read, for files now and later, on its `.claude/projects` and nothing else, never write. An account that cannot be granted SHALL be named on stderr and the others still granted.

#### Scenario: the grant {#deployment/FR-1671/S1}
- **GIVEN** three accounts, one whose grant fails and one with no projects directory
- **WHEN** the script runs
- **THEN** the steward is granted `--x` above and `r-X` on the projects directory of the account that works, never write, the two others are named `unread ACCOUNT: why`, and a call with no account is refused with usage

#### Scenario: the service and timer {#deployment/FR-1671/S2}
- **GIVEN** the role with two accounts
- **WHEN** it plays `waste.yml`
- **THEN** the script is installed executable, the drafts directory exists, the service names the pre-step with both accounts and the `--waste --scan` command, and the timer is daily and persistent
