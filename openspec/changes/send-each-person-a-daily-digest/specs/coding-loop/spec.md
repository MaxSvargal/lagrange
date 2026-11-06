## ADDED Requirements

### Requirement: `coding-loop/FR-178` - a person reads a digest of their loop's day

`mix lagrange.loop digest --person NAME [--since TIME] [--json]` and its
MCP tool SHALL print, with no model call, for the period from `--since`
(default: the end of the last digest sent to NAME, or 24 hours back):
the items waiting on NAME, those `inbox --for person NAME` lists
(`coding-loop/FR-175`) and those `mix gatehouse.openspec.person --person
NAME` lists, each with its age; each change landed in the period with
its tasks, repairs, reviewer rounds and spend, the spend in weighted
tokens with dollars beside for `api` spend, as `coding-loop/FR-172`
gives it; each change parked in the period with its reason; each hold
(`coding-loop/FR-011`, `coding-loop/FR-013`, `coding-loop/FR-062`,
`deployment/FR-242`) in force during the period with its start, end or
`open`, and its reason; and the week's spend against its pace. Every
figure SHALL come from the computation `coding-loop/FR-024` and
`coding-loop/FR-069` use, so the digest and `report` agree for the same
period. A figure from turns with no usage SHALL be marked incomplete.
The digest SHALL be empty when it has no item, no landed or parked
change and no hold.

#### Scenario: one person's day {#coding-loop/FR-178/S1}
- **GIVEN** in the last 24 hours, two changes landed, one parked on a reviewer finding, a quota hold of 40 minutes, and one person item for ana@x and one for ivan@x
- **WHEN** ana@x runs `digest --person ana@x`
- **THEN** it lists her item with its age and not ivan@x's, both landed changes with their spend, the parked change with its reason, the hold with its start and end, and the week's spend against pace

#### Scenario: the digest agrees with the report {#coding-loop/FR-178/S2}
- **GIVEN** the run events of S1
- **WHEN** a person runs `digest --person ana@x --json` and `report` for the same period
- **THEN** each landed change's spend and the totals are equal in both

#### Scenario: a quiet day {#coding-loop/FR-178/S3}
- **GIVEN** no item, no landed or parked change and no hold in the period
- **WHEN** ana@x runs `digest --person ana@x`
- **THEN** it says the digest is empty and exits 0

### Requirement: `coding-loop/FR-179` - a sent digest ends its period

`digest --person NAME --json` SHALL name the end of its period.
`digest --person NAME --sent UNTIL` SHALL record a run event naming the
person and UNTIL, and SHALL print nothing else; the next digest for
NAME with no `--since` SHALL start at the latest UNTIL recorded. A
second `--sent` with an UNTIL no later than the latest recorded SHALL
record nothing and exit 0. The loop SHALL NOT mark a digest sent by
itself.

#### Scenario: a send moves the period {#coding-loop/FR-179/S1}
- **GIVEN** ana@x's digest with its period ending at T
- **WHEN** `digest --person ana@x --sent T` runs, and later `digest --person ana@x`
- **THEN** a run event names ana@x and T, and the later digest's period starts at T

#### Scenario: marking twice changes nothing {#coding-loop/FR-179/S2}
- **GIVEN** the send of S1 recorded
- **WHEN** `digest --person ana@x --sent T` runs again
- **THEN** it exits 0, no run event is added, and the next period still starts at T
