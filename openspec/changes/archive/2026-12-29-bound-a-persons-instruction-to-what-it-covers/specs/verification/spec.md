## ADDED Requirements

### Requirement: `verification/FR-9137` - an instruction commits only what it covers

`mix gatehouse.instruct` SHALL refuse, and commit nothing, when a staged
path matches no `--covers` glob. It SHALL also refuse when a `--covers`
glob matches `openspec/changes/*/contract.yaml` or a path under
`openspec/specs/`, and name `mix gatehouse.openspec.approve CHANGE
--commit`. An empty index SHALL stay allowed.

#### Scenario: a staged path outside the covers is refused {#verification/FR-9137/S1}
- **GIVEN** a listed person with `test/a_test.exs` and `openspec/changes/x/contract.yaml` staged
- **WHEN** they run `mix gatehouse.instruct --covers test/** --words "rewrite ok"`
- **THEN** it exits non-zero naming `openspec/changes/x/contract.yaml`, and HEAD does not move

#### Scenario: covers over an approval path are refused {#verification/FR-9137/S2}
- **GIVEN** a listed person with nothing staged
- **WHEN** they run `mix gatehouse.instruct --covers openspec/** --words "ok"`
- **THEN** it exits non-zero, names `mix gatehouse.openspec.approve CHANGE --commit`, and HEAD does not move

### Requirement: `verification/FR-9138` - a person commit is its listed author's

`Gatehouse.Base.instruction/3` and `Gatehouse.Base.person_commit/3`
SHALL count a commit only when the email of its `Person:` trailer is the
commit's author email and is listed in `persons:` of `.gatehouse.exs` at
the base.

#### Scenario: trailers by another author do not count {#verification/FR-9138/S1}
- **GIVEN** a branch commit authored by `agent@example.com` carrying `Approved-By: person`, `Approval-Rule: instruction`, `Person: Ana <ana@example.com>` and `Covers: test/**`, with `ana@example.com` listed
- **WHEN** `Base.instruction/3` is asked about `test/a_test.exs`
- **THEN** it answers `nil`

#### Scenario: an unlisted author does not count {#verification/FR-9138/S2}
- **GIVEN** a by-name approval commit authored and named by `bo@example.com`, who is not in `persons:` at the base
- **WHEN** `Base.person_commit/3` is asked about the change's `.openspec.yaml`
- **THEN** it answers `nil`

### Requirement: `verification/FR-9139` - a person commit opens only what its rule names

`Gatehouse.Ceilings.by_person/3` SHALL count a person commit for a path
only under that commit's own rule:

- an instruction, when a `Covers:` glob matches the path;
- a by-name approval, when the path lies under an
  `openspec/changes/<name>/` directory the commit changes;
- a ceiling raise, when the path is the ceiling file the commit changes.

A person commit with none of these rules SHALL open nothing.

#### Scenario: an instruction does not open what it does not cover {#verification/FR-9139/S1}
- **GIVEN** `readonly` over `ops/**/*.ceiling` and a listed person's instruction commit with `Covers: test/**` that also changes `ops/x.ceiling`
- **WHEN** `readonly` runs for the agent
- **THEN** it refuses `ops/x.ceiling`

#### Scenario: an approval opens its own change {#verification/FR-9139/S2}
- **GIVEN** a listed person's by-name approval commit that moves `openspec/changes/x/proposed/contract.yaml` to `openspec/changes/x/contract.yaml`
- **WHEN** `readonly` runs for the agent
- **THEN** `openspec/changes/x/contract.yaml` passes

### Requirement: `verification/FR-9140` - a hand-written approval trailer is refused

The commit-msg step SHALL refuse a message with a line starting
`Approved-By:`, and its fix SHALL name `mix gatehouse.openspec.approve
CHANGE --commit`, `mix gatehouse.instruct` and `mix
gatehouse.ceiling.raise`.

#### Scenario: an agent's commit with the trailer is refused {#verification/FR-9140/S1}
- **GIVEN** a commit message "Fix x\n\nApproved-By: person\nPerson: Ana <ana@example.com>"
- **WHEN** the commit-msg step checks it
- **THEN** it reports `approved_by_by_hand` and its fix names the three tasks
