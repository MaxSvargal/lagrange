## ADDED Requirements

### Requirement: `coding-loop/FR-178` - a person reads a digest of their loop's day

`mix lagrange.loop digest --person NAME [--since TIME] [--json]` and its
MCP tool SHALL print, with no model call, for the period from `--since`
(default: the end of the last digest sent to NAME, or 24 hours back):
the items waiting on NAME, those `inbox --for person NAME` lists
(`coding-loop/FR-175`) and those `mix gatehouse.openspec.person --person
NAME` lists, each with its age; each change landed in the period with
its tasks, repairs, reviewer rounds and spend, the spend in the unit of
`coding-loop/FR-172` when it is calibrated and in weighted tokens
otherwise; each change parked in the period with its reason; each hold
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

### Requirement: `coding-loop/FR-179` - each listed person gets the digest once a day

With `loop: [digest: [at: "HH:MM", persons: [NAME, ...]]]` and an
`on_digest:` command, the watch SHALL, once per calendar day per listed
person, at its first tick at or after `at` in the host's local time,
build that person's digest (`coding-loop/FR-178`) and run `on_digest`
with the person and the digest as JSON on its standard input, unless the
digest is empty. Each digest sent SHALL be a run event naming the person
and the period, so a restarted watch SHALL NOT send a second one that
day. A failing or missing command SHALL be a run event, SHALL NOT stop
the loop and SHALL NOT mark the digest sent; the watch SHALL try again
at its next ticks, at most three times that day. The period of the
next digest SHALL start where the last one sent ended.

#### Scenario: the morning digest {#coding-loop/FR-179/S1}
- **GIVEN** `digest: [at: "09:00", persons: ["ana@x", "ivan@x"]]` and a non-empty day for both
- **WHEN** the watch ticks at 09:02
- **THEN** `on_digest` ran once for each person with their own digest, and the run events name both

#### Scenario: a restart does not repeat it {#coding-loop/FR-179/S2}
- **GIVEN** the digests of S1 sent
- **WHEN** the watch restarts at 09:30 and ticks
- **THEN** `on_digest` does not run again that day

#### Scenario: nothing to say {#coding-loop/FR-179/S3}
- **GIVEN** an empty digest for ivan@x
- **WHEN** the watch ticks at 09:02
- **THEN** `on_digest` does not run for ivan@x, and his next digest's period starts where his last sent one ended

#### Scenario: the command fails {#coding-loop/FR-179/S4}
- **GIVEN** an `on_digest` that exits 1
- **WHEN** the watch sends ana@x's digest
- **THEN** the failure is a run event, the loop goes on, and the digest is not marked sent, so the next tick tries again, up to three tries that day
