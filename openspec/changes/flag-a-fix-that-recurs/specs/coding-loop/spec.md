## ADDED Requirements

### Requirement: `coding-loop/FR-1905` - the health pass finds a fix that recurs

The health pass (`coding-loop/FR-1616`) SHALL, at most once per 24 hours, count over the loop repository's checkout and its `main`, for the last 14 days: for each requirement id, the changes whose `.openspec.yaml` `created:` falls in the window and whose `proposal.md`, `design.md` or delta specs cite the id; and for each file under `packages/*/lib`, the merge commits on `main` whose subject holds `without the gate` and that change the file. An id cited by 3 or more such changes SHALL be the finding `recur:ID`. A file changed by 2 or more such merges SHALL be the finding `recur:PATH`. Each finding SHALL name the changes or commits with their dates, and its act SHALL be "write a postmortem before the next change on it". A finding SHALL be resolved when a change with status `approved` has a `## Postmortem` section naming its key.

#### Scenario: an id cited by four new changes in ten days {#coding-loop/FR-1905/S1}
- **GIVEN** a fixture checkout with four changes created within 10 days that cite the fixture id `ID-A`, and three changes created 30 days apart that cite the fixture id `ID-B`
- **WHEN** the health pass runs
- **THEN** it finds `recur:ID-A` naming the four changes and their dates, and nothing for the fixture id `ID-B`

#### Scenario: two ungated hotfixes on one file {#coding-loop/FR-1905/S2}
- **GIVEN** a fixture repository whose `main` holds two merges within 14 days with subjects ending `without the gate` that both change the fixture library file `p/warm.ex`, and one gated merge that changes it too
- **WHEN** the health pass runs
- **THEN** it finds `recur:` with that file naming the two hotfix merges only

#### Scenario: an approved postmortem resolves the finding {#coding-loop/FR-1905/S3}
- **GIVEN** an open `recur:ID-A` alert, then an approved change whose `## Postmortem` names the fixture id `ID-A`
- **WHEN** the health pass runs again
- **THEN** the alert is resolved
