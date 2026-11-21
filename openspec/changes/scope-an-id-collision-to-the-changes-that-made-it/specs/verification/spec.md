## ADDED Requirements

### Requirement: `verification/FR-1363` - an id collision fails only the diff that touches a claimant

At the commit gate and at the hand-back, `openspec.ids.check` SHALL report
a collision none of whose claimants (the changes that declare the id) the
diff against the base's merge base touches as a base note naming the id
and both changes, and SHALL NOT fail on it. A collision with a claimant the
diff touches SHALL fail as before. With no diff to read, and in the landing
run, the check SHALL stay whole-tree and strict.

#### Scenario: a collision already on the base {#verification/FR-1363/S1}
- **GIVEN** a base where changes `a` and `b` both declare `coding-loop/FR-9`, and a lane whose diff touches only change `c`
- **WHEN** the lane's commit gate runs `openspec.ids.check`
- **THEN** the step passes and prints one base note naming `coding-loop/FR-9`, `a` and `b`

#### Scenario: the lane that adds a claimant fails {#verification/FR-1363/S2}
- **GIVEN** the same base, and a lane whose diff adds change `d` declaring `coding-loop/FR-9`
- **WHEN** the lane's commit gate runs `openspec.ids.check`
- **THEN** the step fails naming `coding-loop/FR-9` and `d`

### Requirement: `verification/FR-1364` - an unreserved id is refused for every actor when the claims answer

When the id remote answers, `Gatehouse.OpenSpec.UnreservedIds` SHALL block
an id the commit adds that no reservation or claim holds, for a person and
on the base branch as for an agent, with the fix
`mix gatehouse.openspec.id_next --claim ID`. With no remote, or a remote
that does not answer, the finding SHALL stay advisory.

#### Scenario: a person's commit on the base branch {#verification/FR-1364/S1}
- **GIVEN** a commit on the base branch by a person that adds `verification/FR-77` with no reservation, and a claim remote that answers
- **WHEN** the guard runs
- **THEN** it reports one blocking finding naming `verification/FR-77` and the claim command
