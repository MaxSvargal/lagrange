## ADDED Requirements

### Requirement: `gates/FR-070` - a trunk push is a push to a trunk remote

The push hook SHALL treat a pushed ref as a trunk push only when its
remote ref is a trunk branch and the remote it is pushed to is one of
`githooks.push.trunk_remotes`. When the setting is absent, the trunk
remotes SHALL be the remote the base branch tracks
(`branch.<base>.remote`), or `origin` when the base tracks none. A push
of a trunk branch to any other remote SHALL run the branch task, as a
branch push does. The hook SHALL take the remote's name from its first
argument, and its URL from its second argument when the name is a URL.

#### Scenario: a push of main to a mirror runs the branch task {#gates/FR-070/S1}
- **GIVEN** a repository whose `main` tracks `origin`, a second remote `mirror`, and no recorded prepush pass for the head
- **WHEN** `main` is pushed to `mirror`
- **THEN** the hook runs the branch task, the push succeeds when that task passes, and no line of its output says trunk

#### Scenario: the trunk's own remote still needs the pass {#gates/FR-070/S2}
- **GIVEN** the same repository and no recorded prepush pass for the head
- **WHEN** `main` is pushed to `origin`
- **THEN** the hook refuses the push, naming the missing pass

#### Scenario: configured trunk remotes {#gates/FR-070/S3}
- **GIVEN** `githooks: [push: [trunk_remotes: ["origin", "server"]]]` and no recorded prepush pass for the head
- **WHEN** `main` is pushed to `server`, and then to `mirror`
- **THEN** the first push is refused, naming the missing pass, and the second runs the branch task
