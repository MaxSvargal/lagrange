## ADDED Requirements

### Requirement: `coding-loop/FR-890` - an account signed out twice in a row leaves the pool until its credentials change, and a person is told once

When a turn on a pool account returns `not signed in` a second time with
no successful turn on that account between, the turn pool SHALL skip that
account until the mtime of its credentials file changes or the file
appears, SHALL open one item for the person keyed by the account that
names the account and its login command, and SHALL open no further notice
for that account. The item SHALL close when the credentials file appears
or changes.

#### Scenario: the second refusal takes the account out {#coding-loop/FR-890/S1}
- **GIVEN** a pool of two accounts whose first has no credentials file and a scripted agent that answers `not signed in` for it
- **WHEN** four turns run, with the sign-in hold's time passing between them
- **THEN** the first account is tried exactly twice, the other runs every turn, and one open item for the person names the first account's login command

#### Scenario: a sign-in brings it back and closes the item {#coding-loop/FR-890/S2}
- **GIVEN** the pool of S1 after the item opened
- **WHEN** the first account's credentials file is written and a turn runs
- **THEN** the turn may take the first account and the item is closed
