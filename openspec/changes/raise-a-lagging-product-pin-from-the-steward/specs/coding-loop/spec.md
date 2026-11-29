## ADDED Requirements

### Requirement: `coding-loop/FR-721` - the steward reads how far each product's pin is behind green main

Each steward pass SHALL, for each repository its policy names whose base
`mix.lock` pins Lagrange by git, count the commits between the locked
commit and Lagrange's green main (the mirror's `green` ref, else `main`),
append one `pin_lag` event with the repository, the locked commit, the
target and the count, and show the count per repository in `status` and
`metrics`.

#### Scenario: a pin 112 commits behind green is read {#coding-loop/FR-721/S1}
- **GIVEN** a product whose base `mix.lock` pins Lagrange at a commit 112 commits behind the mirror's `green`, and `main` one commit past `green`
- **WHEN** the steward passes
- **THEN** one `pin_lag` event reads 112 against `green`, and `status` shows 112 for the product

### Requirement: `coding-loop/FR-722` - the steward raises a pin past its lag ceiling

When a repository's pin lag is over `pin_lag_max` (default 50 commits)
and no pin raise or pin bump of that repository is open, the steward
SHALL start one raise of the pin to the green sha through the path of
`coding-loop/FR-653`, graded by the product's `finish_gate` and landed
through its land queue or train. A red raise SHALL leave the pin and keep
one item keyed `pin-raise:<repo>` naming the sha, the failing step and
its last lines, and that sha SHALL NOT be tried again. A repository whose
raise mode is `manual` SHALL get the item and no raise.

#### Scenario: a lagging pin is raised {#coding-loop/FR-722/S1}
- **GIVEN** the product of `coding-loop/FR-721/S1` and `pin_lag_max` 50
- **WHEN** the steward passes
- **THEN** one raise to the `green` sha starts on `lagrange-pin/<sha>` cut from the product's base head

#### Scenario: an open raise blocks a second one {#coding-loop/FR-722/S2}
- **GIVEN** a raise of the product still open
- **WHEN** the steward passes twice
- **THEN** no second raise starts

#### Scenario: a red raise is not retried on the same sha {#coding-loop/FR-722/S3}
- **GIVEN** a raise to sha `s1` that ended red at `precommit`
- **WHEN** the steward passes while `green` is still `s1`, and again after `green` moves to `s2`
- **THEN** the first pass starts nothing and keeps one `pin-raise` item naming `s1` and `precommit`, and the second starts a raise to `s2`
