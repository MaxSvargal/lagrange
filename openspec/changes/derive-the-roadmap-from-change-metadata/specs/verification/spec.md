## ADDED Requirements

### Requirement: `verification/FR-1011` — the roadmap is derived from change metadata

A draft SHALL be planned when it holds `design.md`, `tasks.md` and a
contract (or the proposed contract `verification/FR-1017` names), or when
its metadata sets `skip_specs: true` and it holds `tasks.md`, and its
metadata does not read `plan: ready`. A maintenance draft SHALL be a
planned draft with `skip_specs: true`, `origin: agent` and
`blast_radius: contained` that holds a proposal and tasks and no `specs/`
folder or contract.

`mix gatehouse.openspec.roadmap` SHALL print, from the metadata of every
change on the tree read through the product's dialect: waves, where wave 0
holds open changes whose dependencies are all archived and wave n holds
open changes whose latest open dependency is in wave n-1; each change's
state (draft to plan; planned draft waiting for approval; approved and
startable; approved and waiting, naming each open dependency; archived);
its radius, `stream:`, `exclusive:`, `milestone:` and `origin:`. For each
milestone in `openspec: [milestones:]` (a name and what a person sees when
it is reached), it SHALL print the open changes it waits on: those marked
with it and every open change they depend on. `--json` SHALL print the
same as JSON, and `--markdown` as a table. The task SHALL write no file.

#### Scenario: three changes in order {#verification/FR-1011/S1}
- **GIVEN** archived A, approved B depending on A, and draft C depending on B
- **WHEN** the task runs
- **THEN** B is in wave 0 and startable, C is in wave 1 and a draft, A is archived, and no file changed

#### Scenario: a dialect's names {#verification/FR-1011/S2}
- **GIVEN** a product whose dialect maps `depends_on` to `x-depends-on` and `stream` to `x-stream`
- **WHEN** the task runs with `--json`
- **THEN** the output uses the platform's names and the same waves as with the platform's own metadata

#### Scenario: a milestone {#verification/FR-1011/S3}
- **GIVEN** `milestones: [m1: "a company with its warehouses"]`, open change B marked `milestone: m1`, and open change A that B depends on
- **WHEN** the task runs
- **THEN** m1 is printed with its text, waiting on A and B; once both are archived it is printed as reached

#### Scenario: a maintenance draft {#verification/FR-1011/S4}
- **GIVEN** a draft with `skip_specs: true`, `origin: agent`, a proposal and tasks
- **WHEN** the task runs
- **THEN** the draft is planned and waiting for approval, marked as maintenance

### Requirement: `verification/FR-1012` — a broken dependency graph is a finding

The status check SHALL report a cycle in `depends_on`, naming its
changes in order; a dependency that names no change on the tree or in
the archive index; and, when `openspec: [streams:]` lists the product's
streams, a `stream:` not in the list.

#### Scenario: a cycle {#verification/FR-1012/S1}
- **GIVEN** B depends on C and C depends on B
- **WHEN** the status check runs
- **THEN** it fails naming B and C, and the roadmap puts neither in a wave

#### Scenario: a dangling dependency {#verification/FR-1012/S2}
- **WHEN** a change depends on `155` and no change `155` exists on the tree or in the archive
- **THEN** the status check fails naming the change and `155`

#### Scenario: an archived dependency {#verification/FR-1012/S3}
- **GIVEN** a change that depends on `B`, and `B` archived under a date-prefixed folder and listed in the archive index
- **WHEN** the status check runs
- **THEN** it reports nothing for that dependency
