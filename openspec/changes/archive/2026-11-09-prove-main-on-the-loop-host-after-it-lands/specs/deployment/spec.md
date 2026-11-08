## ADDED Requirements

### Requirement: `deployment/FR-258` - the loop host proves each landed main and moves green forward on a pass

For the repository marked `prepush: true`, the loop_host play SHALL install `/usr/local/bin/lagrange-green` and a `post-receive` hook on its mirror. The hook SHALL, for each push of `refs/heads/main` that is not a deletion, start `lagrange-green <mirror> <sha> <lagrange-prepush>` in the background as the prepush account, and SHALL start nothing for another ref. `lagrange-green` SHALL run `lagrange-prepush main <sha>` and wait for it. On a pass it SHALL set `refs/heads/green` to the sha when `green` is absent or an ancestor of the sha, and remove `lagrange-green-failed` from the mirror. On a failure, a refused start, or a `green` that is not an ancestor, it SHALL leave `green` and write `<sha><TAB><log path or reason>` to `lagrange-green-failed`. A loop's checkout of the repository follows the branch its row names; the loops of Lagrange name `green`. A repository not marked `prepush: true` SHALL get no hook.

#### Scenario: the converge installs the helper and the hook {#deployment/FR-258/S1}
- **GIVEN** a repository row marked `prepush: true` that `dev1` works in
- **WHEN** the loop play converges, and then converges again
- **THEN** `lagrange-green` and the mirror's `post-receive` hook exist and the hook names `refs/heads/main` and `dev1`, the second converge reports no change, and a repository not marked gets no hook

#### Scenario: a push of main is proved and green follows a pass {#deployment/FR-258/S2}
- **GIVEN** the converged mirror with no `green`
- **WHEN** `main` is pushed to the mirror, and separately another branch is pushed
- **THEN** the push of `main` starts one prepush run that passes and creates `green` at the sha, with no marker, and the other branch starts none

#### Scenario: a failed proof leaves green and names the log {#deployment/FR-258/S3}
- **GIVEN** `mix prepush` fails
- **WHEN** `main` is pushed to the mirror
- **THEN** `green` is unchanged and `lagrange-green-failed` holds the sha and the run's log path; a later pass removes the marker

#### Scenario: green moves forward only {#deployment/FR-258/S4}
- **GIVEN** `green` is an ancestor of the pushed sha, or is not
- **WHEN** the proof passes
- **THEN** `green` moves to the sha in the first case, and in the second stays and the marker says it is not an ancestor
