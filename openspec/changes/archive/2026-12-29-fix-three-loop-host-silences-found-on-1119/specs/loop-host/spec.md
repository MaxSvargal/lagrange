## ADDED Requirements

### Requirement: `deployment/FR-441` - an enabled steward without its checkout fails the converge

With `lagrange_steward_enabled: true`, the converge of the `loop_host`
role SHALL fail the play, naming the checkout path, the mirror and the
branch, when the mirror lacks the steward's branch, when the clone or the
fetch of the checkout fails, or when after the task the checkout is not a
git checkout on that branch. It SHALL write `steward: [every_minutes: N]`,
N being the timer's period in minutes, into the host profile of the
account whose loop database the steward writes, and into no other
account's profile. With the steward disabled, the converge SHALL neither
fail for the checkout nor write the `steward:` entry.

#### Scenario: a mirror without the branch fails {#deployment/FR-441/S1}
- **GIVEN** `lagrange_steward_enabled: true` and a mirror without the steward's branch
- **WHEN** the `loop_host` role converges
- **THEN** the play fails at the steward checkout task with a message naming the checkout, the mirror and the branch

#### Scenario: a failed fetch fails {#deployment/FR-441/S2}
- **GIVEN** the steward enabled, an existing checkout, and a fetch that exits non-zero
- **WHEN** the role converges
- **THEN** the play fails at that task and names the fetch's error

#### Scenario: the profile names the steward for one account {#deployment/FR-441/S3}
- **GIVEN** the steward enabled with a period of `5min` writing the database of account `lagrange`, and a second loop account `resher`
- **WHEN** the role converges
- **THEN** the host profile of `lagrange` holds `steward: [every_minutes: 5]` and the profile of `resher` holds no `steward:` entry

#### Scenario: a disabled steward changes nothing {#deployment/FR-441/S4}
- **GIVEN** `lagrange_steward_enabled: false` and no steward checkout
- **WHEN** the role converges
- **THEN** the play does not fail for the checkout and no profile holds a `steward:` entry

### Requirement: `deployment/FR-442` - the converged marker names what was converged and when

Each converge of the `loop_host` role SHALL write the marker of
`deployment/FR-304` as a file that keeps its first line `loop_host` and
then holds `commit:`, the full commit of the Lagrange checkout the
converge ran from, `source:`, the repository and ref the host takes that
commit from, and `at:`, the time of the converge in UTC. A converge from a
checkout with uncommitted changes SHALL write `dirty: true`. The refusal
of `deployment/FR-304` SHALL keep reading the marker's presence only.

#### Scenario: a converge writes its commit {#deployment/FR-442/S1}
- **GIVEN** a Lagrange checkout at commit C with a clean tree, converging a host whose source is the mirror's `main`
- **WHEN** the `loop_host` role converges
- **THEN** the marker's first line is `loop_host` and it holds `commit: C`, the source and the converge time

#### Scenario: a second converge updates the marker {#deployment/FR-442/S2}
- **GIVEN** a marker naming commit A
- **WHEN** the role converges from commit B
- **THEN** the marker names B and the new time

#### Scenario: the local refusal still holds {#deployment/FR-442/S3}
- **GIVEN** a marker in the new form
- **WHEN** a local ansible run is attempted on that host
- **THEN** it is refused as `deployment/FR-304` says
