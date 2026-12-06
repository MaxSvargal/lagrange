## ADDED Requirements

### Requirement: `verification/FR-9123` - the backlog pass reports duplicate and stale open changes

`mix gatehouse.openspec.backlog --hygiene` SHALL print each pair of open changes whose names share a leading run of three or more words, or whose related score of one proposal against the other is above the pair threshold, once per pair, and each open change with no commit to its directory and no loop run in 30 days.

#### Scenario: a near-duplicate pair is named once {#verification/FR-9123/S1}
- **GIVEN** open changes `bound-every-gate-wait`, `bound-every-gate-wait-and-say-why` and `name-the-host`
- **WHEN** `mix gatehouse.openspec.backlog --hygiene` runs
- **THEN** it prints the pair of the first two once and no pair with `name-the-host`

### Requirement: `verification/FR-9124` - a fully ticked change no loop runs is archived by rule

Once a day the steward's backlog pass SHALL archive, through the loop's archive commit and the repository's land queue, each open change on main whose every task is ticked, that no live loop runs, and for which `archive_ready` names no reason. A change with a reason, or whose archive fails, SHALL stay open and be listed with the reason in the pass's digest item.

#### Scenario: a ticked change is archived, one with a reason is listed {#verification/FR-9124/S1}
- **GIVEN** two open changes with every task ticked and no loop, the second with an `archive_ready` reason
- **WHEN** the backlog pass runs
- **THEN** the first is archived in one commit and the second stays open, listed with its reason

### Requirement: `verification/FR-9125` - agents' new drafts are capped while the backlog is over its ceiling

While the open changes exceed the backlog ceiling, a commit that adds a change directory whose `origin` is `agent` SHALL be refused when ten such directories were added on main that UTC day, naming the related open changes. A change directory whose `origin` is `person` SHALL never be counted or refused.

#### Scenario: the eleventh agent draft of a day over the ceiling is refused {#verification/FR-9125/S1}
- **GIVEN** open changes above the ceiling and ten agent drafts added on main today
- **WHEN** a commit adds an eleventh agent draft, and another commit adds a person's draft
- **THEN** the first is refused naming related open changes, and the second is accepted
