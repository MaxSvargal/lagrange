## ADDED Requirements

### Requirement: `coding-loop/FR-12419` - a machine state is one item per repository and cause

The watch SHALL keep one open `wait` item per repository and cause for the changes that wait on a machine state (a slot
of one pool, a claim a running loop holds, a usage limit of one account). Its text SHALL hold the cause and the count of
changes, and its data the list of them. A change that joins or leaves the cause SHALL revise that item and open none.
`mix lagrange.loop status` SHALL list the cause on one line under `Waiting:`, with the count.

#### Scenario: many changes wait on one pool {#coding-loop/FR-12419/S1}
- **GIVEN** 40 approved changes that wait on a slot of one pool and 2 that wait on a claim of one running loop
- **WHEN** the watch ticks twice, one of the 40 having started between the ticks
- **THEN** the repository has two open `wait` items, the first with the count 39 and the 39 names

### Requirement: `coding-loop/FR-12431` - an item whose condition is over closes at the next tick

At each tick the watch SHALL close, in one update per class and with `closed_as` `cleared`, every undecided item whose
condition is over, whoever it is addressed to: a refusal by a usage limit whose reset time passed, a `raised` item no
run waits on, an alert on a unit or scope the host no longer has, and an ask whose run ended or is gone, whatever
checkout or host it was raised in. An item somebody decided SHALL stay as it is.

#### Scenario: a limit that reset {#coding-loop/FR-12431/S1}
- **GIVEN** a `raised` item for the person on a limit refusal whose reset time passed, one whose reset is in an hour, and one the person decided
- **WHEN** the watch ticks
- **THEN** only the first closes, as `cleared`

#### Scenario: a scope and a checkout that are gone {#coding-loop/FR-12431/S2}
- **GIVEN** an alert on the failed `session-12.scope` the host no longer lists, and an ask item of a checkout this host lacks whose run is abandoned
- **WHEN** the watch ticks
- **THEN** both items are closed

### Requirement: `coding-loop/FR-12432` - one command settles a class of items

`mix lagrange.loop decide --match KIND[,KEY-GLOB] ANSWER --dry-run|--apply` SHALL settle every open undecided item of the
repository whose kind is KIND and whose key matches KEY-GLOB; `*` SHALL match every kind. With `--dry-run` it SHALL
change nothing and print the count per kind and addressee and three examples. With `--apply` it SHALL record ANSWER and
who decided on each item, in one update, and print the count. It SHALL refuse a call with neither switch, and SHALL
leave the asks of waiting runs, printing how many it left. An item decided between the two calls SHALL keep its first
decision (`coding-loop/FR-206`). An `--apply` by the orchestrator SHALL leave the person's items and print their count.

#### Scenario: a dry run, then the act {#coding-loop/FR-12432/S1}
- **GIVEN** 100 open `alert` items keyed `health:unit:dev1:session-N.scope`, 5 other alerts and one waiting run's ask
- **WHEN** `decide --match 'alert,health:unit:*' close --dry-run` runs, then the same with `--apply`
- **THEN** the first prints 100 and three examples and closes nothing, and the second closes the 100 with one decision each and leaves the 5 alerts and the ask

#### Scenario: the person's items stay the person's {#coding-loop/FR-12432/S2}
- **GIVEN** two open `raised` items, one for the person and one for the orchestrator
- **WHEN** `decide --match raised close --apply --by orchestrator` runs
- **THEN** only the orchestrator's item closes and the output says one item of the person was left
