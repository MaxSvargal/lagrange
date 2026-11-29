## ADDED Requirements

### Requirement: `deployment/FR-1526` - only a check host proves main whole each night

The role SHALL install and enable `lagrange-green-full.timer` and its service for a repository only on a host listed as a check host of that repository. On any other host it SHALL remove both units and disable the timer.

#### Scenario: the loop host has no nightly proof {#deployment/FR-1526/S1}
- **GIVEN** a loop host with a prepush row and no check-host entry for itself
- **WHEN** the role converges
- **THEN** no `lagrange-green-full.timer` is present or enabled for the account

#### Scenario: the check host has it {#deployment/FR-1526/S2}
- **GIVEN** a host that is a check host of the repository
- **WHEN** the role converges
- **THEN** `lagrange-green-full.timer` is enabled

### Requirement: `deployment/FR-1527` - the check host proves the mirror's main and moves the mirror's green

On a check host, `lagrange-green` SHALL fetch `main` and `green` from the loop host's mirror right before the proof and prove that `main`. On a pass it SHALL push the proved sha to the mirror's `refs/heads/green`, leased on the fetched green. A refused lease or an unreachable mirror SHALL leave green unchanged and SHALL write `lagrange-green-failed` with the reason.

#### Scenario: a pass moves the mirror's green {#deployment/FR-1527/S1}
- **GIVEN** a bare mirror with main M ahead of green G, and a check-host copy at G
- **WHEN** `lagrange-green` passes
- **THEN** the mirror's green is M, and the next forward leaves the copy's green at M

#### Scenario: a moved green refuses the push {#deployment/FR-1527/S2}
- **GIVEN** the mirror of S1, whose green moves to G2 during the proof
- **WHEN** `lagrange-green` passes
- **THEN** the mirror's green stays G2 and `lagrange-green-failed` names the lease
