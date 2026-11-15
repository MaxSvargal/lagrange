## ADDED Requirements

### Requirement: `coding-loop/FR-492` - the watch starts first the changes that the most work waits on

The watch SHALL order the approved changes it may start by priority, then by the number of open changes that wait on each through unmet dependencies (`verification/FR-1293`), directly or transitively, most first, then by change id. A change's priority SHALL be the lowest of its own `priority:` and the `priority:` of every open change that waits on it so, and the start order and the hold of `coding-loop/FR-233` SHALL read that priority. `status` and `brief --orchestrator` SHALL print beside each approved change the number of changes waiting on it and, for an inherited priority, the change it came from.

#### Scenario: the blocker starts first {#coding-loop/FR-492/S1}
- **GIVEN** room for one loop, startable approved changes `a-blocker` and `b-leaf` with no priority, three open changes waiting on `a-blocker` (two of them transitively) and none on `b-leaf`
- **WHEN** the watch decides the starts
- **THEN** it starts `a-blocker` and lists `b-leaf` as waiting on the machine's limit

#### Scenario: a person's priority still leads {#coding-loop/FR-492/S2}
- **GIVEN** room for one loop, startable B with `priority: 1` and nothing waiting on it, and startable A with `priority: 2` and ten changes waiting on it
- **WHEN** the watch decides the starts
- **THEN** it starts B

#### Scenario: the blocker of a prioritized change under the hold {#coding-loop/FR-492/S3}
- **GIVEN** the `unprioritized` hold, approved X with `priority: 1` depending on Y, and Y approved, startable and with no `priority:`
- **WHEN** the watch decides the starts
- **THEN** it starts Y, and `status` shows Y at priority 1 from X

#### Scenario: a met dependency is not counted {#coding-loop/FR-492/S4}
- **GIVEN** startable A, and C depending on A whose cited requirement ids of A have all landed
- **WHEN** the watch decides the starts
- **THEN** C is not counted among the changes waiting on A, and A inherits no priority from C

### Requirement: `coding-loop/FR-493` - `metrics` shows the dependency chains against their ceilings

`mix lagrange.loop metrics` SHALL open with the base's share of changes waiting on a dependency, its longest chain and its changes with every task ticked that are not archived (`verification/FR-1295`), each beside its ceiling where one is set, and `--json` SHALL hold them under `chains`. While the waiting share or the longest chain on the base is above its ceiling, the watch SHALL keep one orchestrator item naming the figure, its ceiling and the first change of the longest chain, and SHALL close it at the first tick that reads both at or under their ceilings.

#### Scenario: the figures open the report {#coding-loop/FR-493/S1}
- **GIVEN** a base whose `--chains` figures are a waiting share of 25%, a longest chain of 2 and 1 finished change, and ceilings of 30% and 3
- **WHEN** `mix lagrange.loop metrics --json` runs
- **THEN** `chains` holds the three figures and the two ceilings, and the text form prints them on its first lines

#### Scenario: an item while the base is above a ceiling {#coding-loop/FR-493/S2}
- **GIVEN** a base whose longest chain is 4, from F to A, against a ceiling of 3
- **WHEN** the watch ticks twice, then the base moves to a tree whose longest chain is 3 and the watch ticks again
- **THEN** after the first two ticks one orchestrator item names the longest chain, 4, the ceiling 3 and F, and after the third tick it is closed

## MODIFIED Requirements

### Requirement: `coding-loop/FR-271` - a waiting change's item names the root cause it waits on

The watch SHALL give each approved change it does not start a waiting
reason that names why the blocker is still unmet. For a dependency that
is unmet only because requirement ids or modules the change cites have
not landed (`verification/FR-1293`), the reason SHALL name each such id
or module and the open task of the dependency that names it. For a
dependency that is a draft, it SHALL say that. For a dependency that
itself waits, it SHALL name that dependency's own cause. An approved
change whose code loop ended failed or stalled, and which the watch does
not start again, SHALL wait with a reason that names the loop, its
outcome and when it ended. It SHALL NOT drop out of the waiting list.

#### Scenario: a dependency finished but not archived {#coding-loop/FR-271/S1}
- **GIVEN** approved change B that depends on approved change A, and A has every task ticked and is not archived
- **WHEN** the watch ticks
- **THEN** B starts, and no `wait` item names B

#### Scenario: a chain names the first cause {#coding-loop/FR-271/S2}
- **GIVEN** approved C that depends on approved B, which depends on draft A
- **WHEN** the watch ticks
- **THEN** C's reason names B and that B waits on A, a draft

#### Scenario: a failed loop's change stays in the list {#coding-loop/FR-271/S3}
- **GIVEN** approved change D whose only code loop ended `failed`
- **WHEN** the watch ticks
- **THEN** D starts no loop, and D's open `wait` item names that loop's id, the outcome `failed` and its end time

#### Scenario: a cited requirement that has not landed {#coding-loop/FR-271/S4}
- **GIVEN** approved B depending on approved A, B's tasks naming requirement R that A's delta adds, and A's task 2.1 naming R still open
- **WHEN** the watch ticks
- **THEN** B's open `wait` item names A, R and task 2.1
