## ADDED Requirements

### Requirement: `testing/FR-2072` - the commit gate runs in the test env

The pre-commit hook SHALL run `mix gatehouse.run precommit --tree TREE`
with `MIX_ENV=test`, the env `mix precommit` prefers, and SHALL NOT
pass on the committer's `MIX_ENV`. A worktree whose only build is
`_build/test` SHALL get a verdict on its tree without compiling the dev
env.

#### Scenario: a commit with no MIX_ENV runs the gate in test {#testing/FR-2072/S1}
- **GIVEN** the commit gate fixture with a stand-in `mix` that records `$MIX_ENV` for `gatehouse.run` and then runs the real `mix`, and no `MIX_ENV` in the committer's environment
- **WHEN** a person commits a staged change
- **THEN** the stand-in recorded `test` and the commit is made

#### Scenario: the committer's env does not reach the gate {#testing/FR-2072/S2}
- **GIVEN** the same stand-in and `MIX_ENV=dev` in the committer's environment
- **WHEN** a person commits a staged change
- **THEN** the stand-in recorded `test`
