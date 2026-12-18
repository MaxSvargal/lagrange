## ADDED Requirements

### Requirement: `testing/FR-9183` - a push to GitHub runs no check

The shipped `pre-push` hook SHALL run no check on a push whose remote URL is on `github.com`, a push to `main` included (owner grant 31, 2026-12-15), and SHALL print one line saying so. Any other remote SHALL be checked as before.

#### Scenario: main pushed to GitHub {#testing/FR-9183/S1}
- **GIVEN** a head with no recorded `precommit` pass
- **WHEN** it is pushed to `main` at `git@github.com:org/repo.git`, then at a local mirror path
- **THEN** the first push exits 0 with no `mix` call, and the second runs `mix gatehouse.passed precommit`
