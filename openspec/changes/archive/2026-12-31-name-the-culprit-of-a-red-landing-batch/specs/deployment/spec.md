## ADDED Requirements

### Requirement: `deployment/FR-12309` - the steward's git reads the mirror rewrites

Where the loop host role makes the steward's account, that account's git config SHALL include the rewrites file of the
rows' `git_insteadof` urls (`deployment/FR-302`), before the steward's checkout is compiled. With no url listed, no
include SHALL be added.

#### Scenario: the steward fetches from the mirror {#deployment/FR-12309/S1}
- **GIVEN** a row whose `git_insteadof` lists a url of another row's repository
- **WHEN** the host is converged
- **THEN** that url resolves to the mirror for the steward's account, a second converge changes nothing, and where the role makes no steward account its config is left as it was
