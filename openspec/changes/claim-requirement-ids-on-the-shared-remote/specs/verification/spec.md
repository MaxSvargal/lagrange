## ADDED Requirements

### Requirement: `verification/FR-1158` - id_next claims each id on the shared remote

`mix gatehouse.openspec.id_next` SHALL claim each id it prints by
creating `refs/ids/<capability>/<FR-n>` on the configured remote with a
push that does not force, SHALL NOT print an id whose ref already exists
there, whoever made it, and SHALL keep `gatehouse/ids.tsv` as the local
cache. With `--claim ID...` it SHALL claim the ids given and fail on a
taken one, naming the holder and the next free id. It SHALL delete the
ref of an id the base branch declares. When the remote is not
configured or does not answer, it SHALL print the ids from the local
file, warn on stderr, and exit 0.

#### Scenario: two clones in turn {#verification/FR-1158/S1}
- **GIVEN** a bare remote and two clones of it, `a` and `b`, whose highest `verification` id is `verification/FR-010`
- **WHEN** `id_next verification` runs in `a`, then in `b`
- **THEN** `a` gets `verification/FR-011`, `b` gets `verification/FR-012`, and the remote holds `refs/ids/verification/FR-011` and `FR-012`

#### Scenario: a lost race takes the next number {#verification/FR-1158/S2}
- **GIVEN** the fixture of S1, and the ref for `verification/FR-011` created on the remote by `b` after `a` listed the remote
- **WHEN** `a` claims `verification/FR-011`
- **THEN** the push is rejected, `a` claims `verification/FR-012` instead, and prints only that

#### Scenario: an unreachable remote does not block {#verification/FR-1158/S3}
- **GIVEN** the fixture of S1 with the remote path removed
- **WHEN** `id_next verification` runs in `a`
- **THEN** it prints `verification/FR-011`, warns that claims are not shared, exits 0, and `ids.tsv` lists the id

#### Scenario: a declared id frees its ref {#verification/FR-1158/S4}
- **GIVEN** the fixture of S1 after `a` claimed `verification/FR-011` and the base branch then declared it
- **WHEN** `id_next verification` runs in `b`
- **THEN** `b` gets `verification/FR-012` and the remote no longer holds `refs/ids/verification/FR-011`

#### Scenario: a hand-picked id {#verification/FR-1158/S5}
- **GIVEN** the fixture of S1 after `b` claimed `verification/FR-011`
- **WHEN** `a` runs `id_next --claim verification/FR-011`, then `id_next --claim verification/FR-020`
- **THEN** the first fails naming `b` and `verification/FR-012`, and the second succeeds and creates `refs/ids/verification/FR-020`

#### Scenario: a loop checkout has a server remote {#verification/FR-1158/S6}
- **GIVEN** a loop account whose checkout, or whose prepush clone, has only `origin` or a `server` remote at another URL
- **WHEN** the `loop_host` role converges twice
- **THEN** the first run adds or re-points `server` to the repository's mirror path and the second changes nothing

#### Scenario: a peek lists remote claims {#verification/FR-1158/S7}
- **GIVEN** the fixture of S1 after `b` claimed `verification/FR-011`
- **WHEN** `a` runs `id_next verification --peek`
- **THEN** it shows `verification/FR-012` and creates no ref and no row

### Requirement: `verification/FR-1159` - the lane protocol tells every role to run id_next

`lagrange-lane-protocol`, the skill every role prompt names, SHALL have
a section that tells the agent to run `mix gatehouse.openspec.id_next
CAPABILITY` before it writes a new requirement id, never to pick one by
hand, and to run `mix gatehouse.openspec.id_next --claim ID` for an id
it already wrote. The installed copies for Claude and Cursor SHALL
carry the same text.

#### Scenario: the protocol names the command {#verification/FR-1159/S1}
- **GIVEN** the shipped `lagrange-lane-protocol` skill
- **WHEN** its text is read
- **THEN** it holds a requirement-ids section naming `mix gatehouse.openspec.id_next` and `--claim`

#### Scenario: installed copies agree {#verification/FR-1159/S2}
- **GIVEN** the skills installed for Claude and for Cursor into a scratch project
- **WHEN** each `lagrange-lane-protocol` is read
- **THEN** both hold the section of S1

#### Scenario: the loop prompt reaches the protocol {#verification/FR-1159/S3}
- **GIVEN** a coder, a planner and a reviewer `RolePrompt`
- **WHEN** each renders
- **THEN** each holds the line `Follow lagrange-lane-protocol.`

### Requirement: `verification/FR-1160` - precommit flags a new id nobody reserved

`precommit` SHALL run a step that finds each requirement id the branch
adds against the base ref and reports a finding for each id that has no
reservation row for this branch in `ids.tsv` and no ref on the remote,
and for each id whose ref another branch holds. Each finding SHALL name
the fix command, `mix gatehouse.openspec.id_next --claim <id>` or the
next free id. An id the base already declares SHALL NOT be reported. A
finding SHALL block only an agent whose remote answers; for any other
actor, a clone with no remote, or an unreachable remote it SHALL be
advisory.

#### Scenario: a hand-picked id {#verification/FR-1160/S1}
- **GIVEN** a branch whose change adds `verification/FR-011` and no reservation exists
- **WHEN** the step runs
- **THEN** it reports one finding that names `mix gatehouse.openspec.id_next --claim verification/FR-011`

#### Scenario: a reserved id {#verification/FR-1160/S2}
- **GIVEN** the branch of S1 after `id_next verification` printed `verification/FR-011` for it
- **WHEN** the step runs
- **THEN** it reports nothing

#### Scenario: another branch holds the id {#verification/FR-1160/S3}
- **GIVEN** the remote holds `refs/ids/verification/FR-011` made by another branch, and this branch adds the same id
- **WHEN** the step runs
- **THEN** the finding names the other branch and the next free id

#### Scenario: an id already on the base {#verification/FR-1160/S4}
- **GIVEN** a branch whose change MODIFIES `verification/FR-011`, which the base declares
- **WHEN** the step runs
- **THEN** it reports nothing

#### Scenario: no remote answers {#verification/FR-1160/S5}
- **GIVEN** the branch of S1 and an unreachable remote
- **WHEN** the step runs
- **THEN** the finding is advisory and the step exits 0

#### Scenario: a person, or a clone with no remote {#verification/FR-1160/S6}
- **GIVEN** the branch of S1, run by a person, or by an agent in a clone with no remote
- **WHEN** the step runs
- **THEN** the finding is advisory and the step exits 0
