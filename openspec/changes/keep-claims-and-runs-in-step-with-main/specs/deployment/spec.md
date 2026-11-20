## ADDED Requirements

### Requirement: `deployment/FR-453` - a push of main that leaves green behind is refused unless the landing names it

For each repository whose loops follow `green` (its row's `branch` is
`green`), the loop_host play SHALL set `receive.advertisePushOptions` on
its mirror and install a `pre-receive` hook that refuses a push updating
`refs/heads/main` unless the same push sets `refs/heads/green` to the same
commit, or the push carries the push option `lagrange-green=pending`,
naming `main`, `green` and the landing command in the refusal. The landing
command (`coding-loop/FR-032`) SHALL send that option when it pushes
`main` alone (`coding-loop/FR-600`, a finish gate other than `prepush`),
and SHALL send both refs in one atomic push otherwise. A push with the
option SHALL be accepted and the proof request of `deployment/FR-262`
written as for any `main` push. A deletion of `main` SHALL be refused. The
hook SHALL accept every push that does not update `main`, SHALL NOT see
the proof's own moves of `green` (local ref updates of `lagrange-green`,
`deployment/FR-258`), and SHALL start no process. A repository whose loops
follow `main` SHALL get no such hook. A second converge SHALL change
nothing.

#### Scenario: a hand push of main alone is refused {#deployment/FR-453/S1}
- **GIVEN** a converged mirror of a repository whose row names `branch: green`, with `main` and `green` at M0
- **WHEN** a client pushes M1 to `main` alone with no push option
- **THEN** the push is refused naming `main`, `green` and the landing command, and both refs stay at M0

#### Scenario: a landing's pushes are accepted {#deployment/FR-453/S2}
- **GIVEN** the mirror of S1
- **WHEN** a client pushes M1 to `main` and `green` in one atomic push; then M2 to `main` alone with `-o lagrange-green=pending`; then `lane/x`
- **THEN** all three are accepted, `green` names M1, `main` names M2, and the mirror's proof request names M2

#### Scenario: a repository that follows main gets no guard {#deployment/FR-453/S3}
- **GIVEN** a row whose `branch` is `main`
- **WHEN** the play converges twice
- **THEN** its mirror has no `pre-receive` hook, and the second converge reports no change
