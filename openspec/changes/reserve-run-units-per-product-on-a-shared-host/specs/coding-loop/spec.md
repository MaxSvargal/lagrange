## ADDED Requirements

### Requirement: `coding-loop/FR-532` - a product declares a reserve of run units

A repository's `loop:` section MAY hold `reserve_runs`, a non-negative
integer, default 0; the loop SHALL refuse any other value, naming the key.
The host profile MAY hold `reserve_runs`, a map from a checkout's directory
name to a non-negative integer; the entry naming a checkout SHALL replace
that checkout's `loop:` value, and `status` SHALL name the source as
`profile` or `loop`. Each watch tick SHALL write its repository's demand
row in the loop database, keyed by the checkout's root: the reserve, the
run units it has running and the number of its approved changes that this
tick held only by the limit of `coding-loop/FR-321`, with the tick's time
and the watch's interval. A demand row SHALL be live while its time is
newer than three of its watch's intervals, the liveness of a want in
`coding-loop/FR-192`.

#### Scenario: a profile entry wins {#coding-loop/FR-532/S1}
- **GIVEN** a checkout `resher` whose `loop:` holds `reserve_runs: 1` and a profile holding `reserve_runs: %{"resher" => 3}`
- **WHEN** its watch ticks
- **THEN** its demand row holds reserve 3, and `status` shows `reserve 3 (profile)`

#### Scenario: a bad value {#coding-loop/FR-532/S2}
- **GIVEN** a `loop:` section holding `reserve_runs: -1`
- **WHEN** the loop reads its config
- **THEN** it refuses, naming `reserve_runs` and expecting a non-negative integer

#### Scenario: the demand row {#coding-loop/FR-532/S3}
- **GIVEN** a checkout with reserve 3, 1 run unit and 4 approved changes ready, under a limit that leaves it room for 2
- **WHEN** its watch ticks
- **THEN** it starts 2, and its demand row holds reserve 3, 3 running and 2 waiting

### Requirement: `coding-loop/FR-533` - a watch's room leaves the waiting products' unused reserves free

A watch's room SHALL be the limit of `coding-loop/FR-321` less every run
unit of the account, less, for each other repository whose demand row is
live and holds at least one waiting change, its reserve less its running
units, counted from 0. A unit SHALL be counted to the repository of the
loop row whose id it names; a unit no loop row names SHALL count against
the limit and to no repository. A repository with no live demand row, or
with no waiting change, SHALL hold nothing back, so its reserve is lent. A
watch SHALL NOT subtract its own reserve, and SHALL stop no running unit
to meet another's reserve. A change held by a reserve SHALL wait with the
reason `the machine's limit of N loops at once, R held for <checkouts>`.

#### Scenario: the dev1 case {#coding-loop/FR-533/S1}
- **GIVEN** an account with `turns` 12, `lagrange` with reserve 0 running 12 units with more approved changes ready, and `resher` with reserve 3 running 0 units with 9 approved changes ready
- **WHEN** 3 of `lagrange`'s units end and both watches tick
- **THEN** `resher` starts 3 loops, `lagrange` starts none and its changes wait naming 3 held for `resher`

#### Scenario: an unused reserve is lent {#coding-loop/FR-533/S2}
- **GIVEN** `turns` 12, `resher` with reserve 3 and no approved change ready, and `lagrange` running 8 units with 6 ready
- **WHEN** `lagrange`'s watch ticks
- **THEN** it starts 4

#### Scenario: a reserve in use is not held twice {#coding-loop/FR-533/S3}
- **GIVEN** `turns` 12, `resher` with reserve 3 running 2 units and 5 ready, and `lagrange` running 9 units with 4 ready
- **WHEN** `lagrange`'s watch ticks
- **THEN** it starts none, since 1 unit stays held for `resher`

#### Scenario: a stale demand row {#coding-loop/FR-533/S4}
- **GIVEN** the units of S1, with `resher`'s demand row older than three of its watch's intervals
- **WHEN** 3 of `lagrange`'s units end and `lagrange`'s watch ticks
- **THEN** it starts 3

#### Scenario: no reserve anywhere {#coding-loop/FR-533/S5}
- **GIVEN** a limit of 4, no `reserve_runs` in any `loop:` section or profile, and 3 live run units of another watch's repository
- **WHEN** this watch ticks with room for many starts
- **THEN** it starts one run, as `coding-loop/FR-321/S2`

### Requirement: `coding-loop/FR-534` - status shows each product's reserve and use

`mix lagrange.loop status` and `mix lagrange.loop limits` SHALL print one
row per repository with a live demand row in the loop database, by checkout
directory name: its reserve and source, its running units, its waiting
changes and the units held for it now, after a line with the limit and the
account's units in flight. They SHALL name no change of another repository.
When the reserves of the live rows add up to more than the limit, they SHALL
print a warning naming the sum and the limit.

#### Scenario: two products {#coding-loop/FR-534/S1}
- **GIVEN** the units of `coding-loop/FR-533/S3`
- **WHEN** `lagrange`'s `status` runs
- **THEN** it prints `runs: 11 of 12`, a row `resher: reserve 3 (profile), running 2, waiting 5, held 1` and a row `lagrange: reserve 0 (loop), running 9, waiting 4, held 0`, and no change name of `resher`

#### Scenario: reserves over the limit {#coding-loop/FR-534/S2}
- **GIVEN** `turns` 4 and live rows with reserves 3 and 2
- **WHEN** `limits` runs
- **THEN** it prints a warning that reserves 5 exceed turns 4
