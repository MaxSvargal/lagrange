## ADDED Requirements

### Requirement: `deployment/FR-1495` - a nightly proof that cannot start records why

`lagrange-green` SHALL write `lagrange-green-failed` with the tip and the
reason, and a red `green-full` row when the verdict writer is installed, on
every exit before the proof other than a tip `lagrange-green-full` already
names. When the mirror is not writable it SHALL write that file under the
account's `$XDG_STATE_HOME/lagrange-green/REPO/` instead and exit non-zero.
When the `loop_host` role changes a loop account's groups, it SHALL restart
that account's user manager once no heavy run of the account is held, and
its converge check SHALL fail while the manager's groups lack the loop group.

#### Scenario: a mirror it cannot lock is a recorded red {#deployment/FR-1495/S1}
- **GIVEN** a mirror whose lock directory cannot be created by the account
- **WHEN** `lagrange-green MIRROR HELPER REPO` runs
- **THEN** it exits non-zero and `$XDG_STATE_HOME/lagrange-green/REPO/lagrange-green-failed` names the tip and the lock error

#### Scenario: a group change reaches the user manager {#deployment/FR-1495/S2}
- **GIVEN** a converged loop account whose user manager started before it joined the loop group
- **WHEN** the role converges
- **THEN** the manager is restarted with no heavy run held, and the converge check passes only once the manager's groups hold the loop group
