## ADDED Requirements

### Requirement: `coding-loop/FR-361` - a green main is staged from its verdict

When a green prepush verdict row lands for the main of a row that sets
`serve:` and `staging: [deploy: ARGV]`, and the row holds no `staging` hold,
the host SHALL run the row's deploy command once for that commit, whether or
not the row is watched, and append the deploy's verdict row. A failed deploy
SHALL set the `staging` hold and open an item naming the commit and the log.
A green row for a commit older than the one staged SHALL deploy nothing.

#### Scenario: RESHER main goes green {#coding-loop/FR-361/S1}
- **GIVEN** the RESHER row with `watch: false`, `serve:` and a deploy command, and a green prepush row for main at C
- **WHEN** the row lands
- **THEN** the deploy runs once for C, and a green `serve` verdict row names C

#### Scenario: a failed deploy {#coding-loop/FR-361/S2}
- **GIVEN** a deploy that rolls back because the release did not answer its probe
- **WHEN** it ends
- **THEN** the `staging` hold is set, an item names C and the log, and the next green row deploys nothing until the hold is lifted

#### Scenario: an older green {#coding-loop/FR-361/S3}
- **GIVEN** staging serving C2, and a late green row for C1, an ancestor of C2
- **WHEN** the row lands
- **THEN** nothing is deployed
