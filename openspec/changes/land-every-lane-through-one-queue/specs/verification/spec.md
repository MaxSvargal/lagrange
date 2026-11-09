## ADDED Requirements

### Requirement: `verification/FR-1113` - an archive that puts a spec over its ceiling drafts the split

After the lander of `coding-loop/FR-155` archives a change, it SHALL run
the size check of `verification/FR-071` over each living spec the
archive changed. For each spec larger than its row, and when no open
change's `.openspec.yaml` holds `splits: CAPABILITY` for that spec's
capability, it SHALL write a change `split-the-CAPABILITY-spec` with a
`.openspec.yaml` holding `status: draft`, `splits: CAPABILITY` and the
archived change in `depends_on`, and a `proposal.md` naming the spec, its
size, its row, the change whose archive passed the row, and each
requirement of the spec with its size in bytes, largest first, and SHALL
commit it on the base as `Draft split-the-CAPABILITY-spec`. A change of
that name that is already open SHALL be left as it is. The draft SHALL
NOT edit any spec or ceiling row.

#### Scenario: over the row {#verification/FR-1113/S1}
- **GIVEN** a fixture whose `widgets` spec has a row of 4000 bytes, and a queued change whose delta brings it to 4300
- **WHEN** the lander archives and lands the change
- **THEN** the base holds `openspec/changes/split-the-widgets-spec/` with `status: draft` and `splits: widgets`, its proposal names 4300 and 4000 and lists the spec's requirements largest first, and the ceiling file is unchanged

#### Scenario: a split already planned {#verification/FR-1113/S2}
- **GIVEN** the fixture of S1 and an open change whose metadata holds `splits: widgets`
- **WHEN** the lander archives and lands the change
- **THEN** no `split-the-widgets-spec` is written

#### Scenario: under the row {#verification/FR-1113/S3}
- **GIVEN** a queued change that leaves every spec under its row
- **WHEN** the lander archives and lands it
- **THEN** no split change is written and the base gains only the merge
