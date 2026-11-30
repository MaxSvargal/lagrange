## ADDED Requirements

### Requirement: `coding-loop/FR-1917` - no coder or reviewer turn waits on the host's load

A coder turn and a reviewer turn SHALL start as soon as an account of the pool and a turn slot of the machine are free (`coding-loop/FR-012`, `coding-loop/FR-240`), whatever the host's load against `load_per_core`. The runner and the reviewer SHALL pass no load bound to the account pool; only the server room of `coding-loop/FR-1922` (this machine under its cores, the check seats under 90% busy) may hold a start. This replaces the turn bound of `coding-loop/FR-412`, `coding-loop/FR-413` and `coding-loop/FR-605` for the loop; `load_per_core` stays the default route floor of `coding-loop/FR-764` and a value `status` shows (`coding-loop/FR-523`).

#### Scenario: a turn starts beside a running one over the load bound {#coding-loop/FR-1917/S1}
- **GIVEN** a host profile and two repositories whose `load_per_core` is 0.5, a load reader that reads 3 on four cores (over 0.5 per core, under the cores), and a coder turn of the first repository's loop that keeps running
- **WHEN** the second repository's loop takes its turn
- **THEN** its turn starts while the first still runs, no `load:` hold is placed, and both loops converge

### Requirement: `coding-loop/FR-1918` - the host profile orders the repositories of one loop database

A host profile MAY hold `order`, a list of distinct repository names (the base name of each checkout), first served first. While a repository listed before this one, or named when this one is not, has a change waiting on the machine's limit or its share (`coding-loop/FR-012`, `coding-loop/FR-522`), the watch SHALL start no code loop and no plan run, and SHALL record each startable change as `waiting behind NAMES, first in the host's order`. A repository SHALL NOT leave a free slot under `coding-loop/FR-522` to a repository listed after it. With no `order`, or with nothing waiting before it, the watch SHALL start as before. A value that is not a list of distinct non-empty strings SHALL refuse the profile, naming `order`.

#### Scenario: a repository waits while one listed before it waits for a slot {#coding-loop/FR-1918/S1}
- **GIVEN** the order `["resher", "lagrange"]`, a limit of 8 and 8 running `resher` loops, and a `resher` tick that left a change waiting on the limit
- **WHEN** one `resher` loop ends and the `lagrange` watch ticks with a startable change and a change to plan
- **THEN** `lagrange` starts nothing and plans nothing, its change waits `waiting behind resher, first in the host's order`, and the next `resher` tick starts its change

#### Scenario: with nothing waiting before it a repository starts as before {#coding-loop/FR-1918/S2}
- **GIVEN** the same order, one running `resher` loop and no `resher` change waiting
- **WHEN** the `lagrange` watch ticks with two startable changes and a change to plan
- **THEN** it starts both and plans the third

#### Scenario: the first repository keeps its slots from one listed after it {#coding-loop/FR-1918/S3}
- **GIVEN** 4 running `resher` loops, 2 running `lagrange` loops and a `lagrange` change waiting under its share
- **WHEN** the `resher` watch ticks with a startable change and a limit of 8
- **THEN** with no order it starts nothing (it leaves the slot to `lagrange`), and with the order it starts the change

#### Scenario: a repository the order does not name comes after every named one {#coding-loop/FR-1918/S4}
- **GIVEN** the order `["resher", "lagrange"]` and a third repository `axonn`
- **WHEN** `axonn` reads the order beside a waiting `resher`, and `resher` reads it beside `axonn`
- **THEN** `resher` is ahead of `axonn`, and `axonn` is behind `resher`

#### Scenario: the host profile holds the order as a list of names {#coding-loop/FR-1918/S5}
- **GIVEN** host profiles with `order: ["resher", "lagrange"]`, with no `order`, and with `order` set to a string, a list of atoms, a list with a repeated name, and a list with an empty name
- **WHEN** each is loaded
- **THEN** the first gives the list, the second gives `[]`, and each of the others refuses with a reason naming `order`

#### Scenario: the loop_host role writes the row's order {#coding-loop/FR-1918/S6}
- **GIVEN** the `loop_host` role's profile template and owner rows with `order: ["resher", "lagrange"]`, with no `order` and with `order: []`
- **WHEN** each row is rendered
- **THEN** the first profile holds `order: ["resher", "lagrange"]` and the other two hold no `order`
