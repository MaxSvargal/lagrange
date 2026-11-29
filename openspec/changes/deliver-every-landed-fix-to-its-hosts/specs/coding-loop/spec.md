## ADDED Requirements

### Requirement: `coding-loop/FR-1915` - the health pass alerts on a deployed Lagrange commit that green moved past over two hours ago

The health pass (`coding-loop/FR-1616`), given the Lagrange checkout it runs in, SHALL fetch that checkout's `origin/green` and read the deployed Lagrange commits: the `commit` line of the host's source record, the checkout's own `HEAD`, and the git `lagrange` pin of the `mix.lock` of each root a watch of the host ticks in (its `watch_tick:` setting). A product checkout no watch ticks in SHALL not be read. For each commit that lacks green, it SHALL take the time green moved past it from the reflog of `origin/green` (the oldest of the newest entries the commit lacks), else green's committer time, and SHALL find `delivery:lag:WHAT` (`host:HOST`, `checkout:REPO` or `pin:REPO`) when that time is over `delivery_lag_hours` (2) ago, naming the commit, the time, green and the act. A commit that holds green, a commit the checkout does not know, and a checkout with no green SHALL give no finding. Each finding SHALL be an alert item of `coding-loop/FR-1617`.

#### Scenario: a host record and a product pin past the bound {#coding-loop/FR-1915/S1}
- **GIVEN** a fixture checkout whose green moved past the host record's commit and a product pin 150 minutes ago, and past a second watched product's pin 30 minutes ago, and an unwatched product checkout pinned like the first
- **WHEN** the health pass runs
- **THEN** it finds `delivery:lag:host:HOST` and `delivery:lag:pin:REPO` for the first product, naming the move time, and nothing for the second or the unwatched one

#### Scenario: a checkout is timed from green's move, not its commits {#coding-loop/FR-1915/S2}
- **GIVEN** a fixture checkout whose `HEAD` lacks a green commit made 60 minutes ago that green took 30 minutes ago
- **WHEN** the health pass runs now and again 91 minutes later
- **THEN** the first pass finds nothing and the second finds `delivery:lag:checkout:REPO`

#### Scenario: no green, a wider bound or no checkout {#coding-loop/FR-1915/S3}
- **GIVEN** the fixture of S1 with a bound of 4 hours, with no checkout given, or with green deleted
- **WHEN** the health pass runs
- **THEN** it finds no `delivery:` finding

### Requirement: `coding-loop/FR-1916` - a run on old code ends after its task and its unit starts it on the installed build

After each task that does not end the run, before the next task starts, the runner SHALL read the loaded modules of the loop's applications whose object file on disk differs from the loaded code. When there is one, it SHALL record a `code_moved` event naming the task, the count and up to five modules, and SHALL end with `{:shutdown, 75}`, so the run unit's `RestartForceExitStatus=75` starts it again and `--loop` resumes it. A run on its last task, and a run whose loaded code matches its object files, SHALL go on.

#### Scenario: stale code ends the run after its first task {#coding-loop/FR-1916/S1}
- **GIVEN** a loop over a change with two tasks whose stale-code reading names one module
- **WHEN** the first task converges
- **THEN** the run records `code_moved` for task 1.1 with that module, ends with `{:shutdown, 75}`, and task 1.2 does not start

#### Scenario: a current build or a last task goes on {#coding-loop/FR-1916/S2}
- **GIVEN** a loop over two tasks with no stale module, and a loop over one task with a stale module
- **WHEN** they run
- **THEN** both converge and neither records `code_moved`
