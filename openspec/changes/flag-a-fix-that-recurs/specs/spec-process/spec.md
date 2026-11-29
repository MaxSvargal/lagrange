## ADDED Requirements

### Requirement: `verification/FR-1602` - a draft on a repeated id carries a postmortem

`mix openspec.check` SHALL report a change with status `draft` that cites a requirement id that 2 or more other changes, created within the 14 days before the draft's `created:` date, also cite, so that with the draft 3 or more changes cite it (the count of `coding-loop/FR-1905`), unless the draft's `proposal.md` has a `## Postmortem` section. That section SHALL hold an `Attempts` list naming each of those other changes with what proved it and why it did not hold, a `Root cause` paragraph, and a line `Decision: redesign` or `Decision: patch` followed by a reason. The finding SHALL name the id, the other changes and each missing part. `mix gatehouse.openspec.approve` SHALL print the same finding for a change it approves and SHALL approve it all the same.

#### Scenario: a fourth draft on one id without a postmortem {#verification/FR-1602/S1}
- **GIVEN** a fixture tree with three changes created within 14 days citing the fixture id `ID-A`, and a new draft citing it with no `## Postmortem`
- **WHEN** `mix openspec.check` runs
- **THEN** it reports the draft, naming the fixture id `ID-A` and the three changes

#### Scenario: a postmortem that leaves out an attempt {#verification/FR-1602/S2}
- **GIVEN** the same draft with a `## Postmortem` whose `Attempts` names two of the three changes and has a `Decision: redesign` line
- **WHEN** `mix openspec.check` runs
- **THEN** it reports the draft, naming the change left out; with all three named it reports nothing

#### Scenario: a person's approval prints the finding and proceeds {#verification/FR-1602/S3}
- **GIVEN** the draft of S1 with no postmortem
- **WHEN** a person runs `mix gatehouse.openspec.approve` on it
- **THEN** the finding is printed, and the change is approved
