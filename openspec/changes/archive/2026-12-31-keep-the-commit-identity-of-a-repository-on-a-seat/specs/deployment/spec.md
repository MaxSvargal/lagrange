## ADDED Requirements

### Requirement: `deployment/FR-12274` - a seat run commits as its sender and leaves a repository's own identity alone

`lagrange-mix` SHALL send the caller's git identity as a record of the run, never as `GIT_AUTHOR_*` or `GIT_COMMITTER_*`. The seat SHALL give it to the command as its global git configuration, which includes the global configuration of the seat's account, and SHALL remove that file when the command ends.

#### Scenario: a repository with its own identity keeps it {#deployment/FR-12274/S1}
- **GIVEN** a command that makes a repository, sets its `user.name` and `user.email` and commits
- **WHEN** it runs on a seat
- **THEN** the commit's author and committer are the repository's, the seat account's own settings still read, and neither variable is set

#### Scenario: a commit in the sent tree is the sender's {#deployment/FR-12274/S2}
- **GIVEN** a seat whose account has an identity of its own
- **WHEN** a command commits in the sent tree
- **THEN** the commit that comes back names the sender as author and committer
