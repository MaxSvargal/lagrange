## ADDED Requirements

### Requirement: `monitoring-console/FR-033` - each loop shows its start queue as reported, without ranking it

The Overview loop card and the Changes page SHALL list, for each loop
that reports `loop.queue/REPO`, its entries in the reported order with
rank, change, state mark and the detail the loop reported: the open
dependencies of a `waiting` entry, the hold, who set it and its text for a
`held` one, and the holder for a `claimed` one. The console SHALL NOT sort,
rank or recompute the queue, and its own forecast (`monitoring-console/FR-003`)
SHALL stay unchanged. The labels follow the language of `monitoring-console/FR-030`.

#### Scenario: the queue is shown in the reported order {#monitoring-console/FR-033/S1}
- **GIVEN** a `loop.queue/lagrange` subject listing `b` rank 1 startable, `a` rank 2 held by `all` set by `person`, and `c` rank 3 waiting on `d`, in an order a sort by name or by the forecast would change
- **WHEN** the Overview page renders
- **THEN** the loop card lists `b`, `a`, `c` in that order, `a` with `person` and the hold text and `c` naming `d`

#### Scenario: the Changes page agrees with the card {#monitoring-console/FR-033/S2}
- **GIVEN** the same subject
- **WHEN** the Changes page renders
- **THEN** the same rank and state mark appear beside `a`, `b` and `c`, and the forecast marks of `monitoring-console/FR-003` are unchanged

### Requirement: `monitoring-console/FR-034` - an empty queue says why, and an unreported one says so

A loop whose `loop.queue/REPO` has no `startable` entry SHALL show
`nothing startable because` and the reported `cause` with its detail. A
loop that has reported no `loop.queue` subject SHALL show `queue not
reported`, and SHALL NOT show an empty list that reads as "nothing
planned". Both texts exist in English and Russian.

#### Scenario: nothing startable shows the cause {#monitoring-console/FR-034/S1}
- **GIVEN** a `loop.queue/resher` subject with 13 held entries and `nothing_startable` `all-hold` set by `person: stop and redistribute load`
- **WHEN** the Overview page renders
- **THEN** the loop card shows `nothing startable because` the all hold, naming `person` and the text

#### Scenario: a loop with no queue subject {#monitoring-console/FR-034/S2}
- **GIVEN** a loop that reports `openspec.change` rows and no `loop.queue` subject
- **WHEN** the Overview page renders in English and in Russian
- **THEN** its card shows `queue not reported` in each language and no empty queue list
