## ADDED Requirements

### Requirement: `coding-loop/FR-12410` - a watch tick refreshes its claims in one push

A watch tick SHALL refresh every claim that is due by one push per 200 claims, each ref under a lease on the value the tick read. A claim whose ref moved since SHALL stay as its new holder wrote it, and SHALL NOT keep the others from being refreshed.

#### Scenario: 130 claims in one push {#coding-loop/FR-12410/S1}
- **GIVEN** a mirror with 130 claims of this loop, all due
- **WHEN** one tick tends them
- **THEN** the mirror received one push and each claim holds the new time

#### Scenario: a claim taken over meanwhile {#coding-loop/FR-12410/S2}
- **GIVEN** three due claims, one of which another holder replaced after the tick read it
- **WHEN** the tick pushes
- **THEN** that claim holds the other holder's text and the other two are refreshed

#### Scenario: a dropped claim is still named {#coding-loop/FR-12410/S3}
- **GIVEN** a merged claim, an idle one and a live one
- **WHEN** one tick tends them
- **THEN** it returns the first two with their reasons and refreshes the third

### Requirement: `coding-loop/FR-12411` - one call acts on several targets

`mix lagrange.loop resume` SHALL take `--change` more than once, and `answer`, `decide` and `release` SHALL take more than one target before their text. The call SHALL try every target, print one outcome line for each, and exit non-zero when any was refused. Each target SHALL be judged by the rules that judge it alone.

#### Scenario: eight changes resumed at once {#coding-loop/FR-12411/S1}
- **GIVEN** eight changes whose loops failed
- **WHEN** one `resume` names them all
- **THEN** each is handed back to the watch and eight lines say so

#### Scenario: one refusal among three {#coding-loop/FR-12411/S2}
- **GIVEN** three items, the second of which only a person may decide
- **WHEN** the orchestrator decides the three in one call
- **THEN** the first and the third are decided, the second is named with its reason, and the exit is non-zero

#### Scenario: one target reads as before {#coding-loop/FR-12411/S3}
- **GIVEN** an `answer` of one run with a text of several words
- **WHEN** it runs
- **THEN** the run holds the whole text

### Requirement: `coding-loop/FR-12412` - a check-in answers a whole tick

Beside the sections of `coding-loop/FR-2037`, `mix lagrange.loop checkin` SHALL print, for each source the host settings name: each lane hand-back whose commit `main` does not hold; the names in the lane queue; for each host the version it runs against `main`; the last full check of `main` with its commit and result; and the count and the newest of the open orchestrator items. Dead holders SHALL be one line with their count. Each section SHALL print at most 20 rows and say how many it left out. A source that cannot be read SHALL be one line that names it.

#### Scenario: what a tick acts on {#coding-loop/FR-12412/S1}
- **GIVEN** two hand-backs, one of whose commits `main` holds though both branches still stand, a queue of three lanes, a host one version behind and a red full check
- **WHEN** `checkin` runs
- **THEN** it names one hand-back, the three lanes, that host and the red commit

#### Scenario: a long list stays short {#coding-loop/FR-12412/S2}
- **GIVEN** 17 dead holders and 45 open items
- **WHEN** `checkin` runs
- **THEN** the holders are one line, the items are 20 lines and "25 more", and `--json` holds all of them

#### Scenario: an unreadable source {#coding-loop/FR-12412/S3}
- **GIVEN** a verdict stream the account may not read
- **WHEN** `checkin` runs
- **THEN** one line names it, the other sections are printed and the exit is 0

### Requirement: `coding-loop/FR-12413` - a run withdrawn for a new reading is no failure on merits

A loop whose only failures are runs withdrawn because their hold is read again (`coding-loop/FR-10469`) SHALL be classed `transient`, SHALL start again under the limits of a transient failure, and SHALL open no item that asks for a request or a task edit.

#### Scenario: the base moved under a hold {#coding-loop/FR-12413/S1}
- **GIVEN** a loop that ended failed, its one failed run withdrawn since a cited file moved on the base
- **WHEN** the watch reads its failures
- **THEN** the loop is transient, its change starts again, and no `merits` item is open

#### Scenario: a real failure beside it {#coding-loop/FR-12413/S2}
- **GIVEN** a loop with such a run and one whose gate was red three times
- **WHEN** the watch reads its failures
- **THEN** the loop is `merits`
