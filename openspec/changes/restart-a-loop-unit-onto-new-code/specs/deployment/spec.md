## ADDED Requirements

### Requirement: `deployment/FR-284` - a converge that moves a loop's code restarts its running unit

For a repository row with `watch`, when the account's unit file exists
and the unit is active, and the converge fast-forwarded the checkout or
ran `mix lagrange.loop setup` with status 0, the play SHALL run
`systemctl --user daemon-reload` and `systemctl --user restart` of the
unit as the account. The play SHALL NOT restart a unit when neither
happened, SHALL NOT restart a unit that was not active (the enable step
starts it), and under check mode SHALL run neither. A restart that
fails SHALL NOT fail the play: the play SHALL print a `warning:` naming
the account and the unit.

#### Scenario: a fast-forward restarts the running unit {#deployment/FR-284/S1}
- **GIVEN** `dev1`'s unit is enabled and active and the mirror is one commit ahead of the checkout
- **WHEN** the loop play converges, and then converges again
- **THEN** the unit is restarted once, after a `daemon-reload`, and the second converge restarts nothing

#### Scenario: a setup that ran restarts the running unit {#deployment/FR-284/S2}
- **GIVEN** `dev1`'s unit is enabled and active and the host profile changes
- **WHEN** the loop play converges
- **THEN** `mix lagrange.loop setup` runs and the unit is restarted once

#### Scenario: a stopped unit is started and a quiet converge leaves it {#deployment/FR-284/S3}
- **GIVEN** a unit that is not active, and then one that is active with nothing moved
- **WHEN** the loop play converges
- **THEN** the first is enabled and started and never restarted, and the second is neither restarted nor started

#### Scenario: a failed restart is named {#deployment/FR-284/S4}
- **GIVEN** `systemctl --user restart` exits 1 for `dev1`'s active unit after a fast-forward
- **WHEN** the loop play converges
- **THEN** the play exits 0 and prints a `warning:` naming `dev1` and the unit
