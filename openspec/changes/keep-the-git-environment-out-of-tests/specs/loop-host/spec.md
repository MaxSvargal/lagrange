## ADDED Requirements

### Requirement: `deployment/FR-2625` - a loop checkout marked bare is a work tree again and an alert

The loop host role SHALL, on each converge, set `core.bare` of a loop
checkout back to `false` when it is `true`, as the checkout's account, and
name the checkout in its output. The health collector SHALL do the same on
each run for every `~/loops/*` checkout of every loop account and write one
line per checkout it found bare, repaired or not, and the health pass SHALL
raise one `bare:PATH` alert per line naming `core.bare = true` as the cause.

#### Scenario: the converge repairs a flipped checkout {#deployment/FR-2625/S1}
- **GIVEN** a loop checkout whose `core.bare` a path-less `git init --bare`
  under its `GIT_DIR` set to `true`
- **WHEN** the role's repair runs on it twice
- **THEN** the first run reports the repair and leaves `core.bare = false`,
  the second reports nothing, and the role names the checkout when it repaired

#### Scenario: the collector repairs and records a flipped checkout {#deployment/FR-2625/S2}
- **GIVEN** a loop account with one flipped checkout and one work tree under
  `~/loops/`
- **WHEN** the health collector runs
- **THEN** `bare-ACCOUNT.txt` holds `repaired PATH` for the flipped one only
  and its `core.bare` is `false`

#### Scenario: each recorded checkout is an alert {#deployment/FR-2625/S3}
- **GIVEN** a `bare-ACCOUNT.txt` with a repaired and an unrepaired line
- **WHEN** the health pass reads it
- **THEN** it raises `bare:PATH` for each, the cause naming `core.bare = true`
  and the unrepaired one's reason, the act naming
  `git -C PATH config core.bare false`
