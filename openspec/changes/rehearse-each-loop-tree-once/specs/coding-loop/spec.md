## ADDED Requirements

### Requirement: `coding-loop/FR-348` - one rehearsal turn serves every change on one lib tree

`mix lagrange.loop rehearse` SHALL accept several changes, and `--stale`
for every open change whose `rehearsal.txt` records another
`packages/lagrange_loop/lib` tree, and SHALL run one rehearsal turn for
all of them. When the turn converges it SHALL write the same record
(`coding-loop/FR-246`) into the `rehearsal.txt` of each named change;
when it does not, it SHALL write none and SHALL exit non-zero naming each
change. `mix lagrange.land` SHALL rehearse its pending changes through
one such run and SHALL commit their records in one commit.

#### Scenario: three stale changes, one turn {#coding-loop/FR-348/S1}
- **GIVEN** a checkout with three open changes whose `rehearsal.txt` names an older lib tree and a fake agent that converges
- **WHEN** `mix lagrange.loop rehearse --stale` runs
- **THEN** the agent is started once and all three records name the current lib tree with outcome `converged`

#### Scenario: a turn that does not converge {#coding-loop/FR-348/S2}
- **GIVEN** the checkout of S1 and a fake agent whose turn fails
- **WHEN** `mix lagrange.loop rehearse --stale` runs
- **THEN** it exits non-zero naming the three changes and no `rehearsal.txt` changes

#### Scenario: the land commits once {#coding-loop/FR-348/S3}
- **GIVEN** a land tree with two pending rehearsals and a fake agent that converges
- **WHEN** the land's rehearsal phase runs
- **THEN** the agent is started once and one commit holds both records
