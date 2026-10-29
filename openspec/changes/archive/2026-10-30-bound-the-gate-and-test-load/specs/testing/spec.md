## ADDED Requirements

### Requirement: `testing/FR-901` — the test and gate load is sized from the machine it runs on

The lane runner SHALL size its load at run time from one budget: the CPU
count scaled by its idle share (never the load average, which disk indexing
inflates), the available memory (macOS `vm_stat` free, inactive and speculative
pages; Linux `MemAvailable`, or a lower cgroup limit), the Docker VM's memory
and CPUs, and the test database's connections. Units SHALL be the smallest of
the CPU bound, the available memory less a reserve divided by the unit's
cost, and the database bound. A unit's cost SHALL be its kind's peak in the
memory baseline, or a conservative estimate when the baseline has none. The
cases SHALL be spread over the units so their total matches the CPU budget,
fewer units with more cases preferred. A unit SHALL start only while live
free memory less the reserve and the costs of units still starting covers its
cost, and always when none runs. An env var SHALL pin each input it names.
The run SHALL print the budget and its binding bound in one line.
`package_repeat`, `product_repeat`, `boundary.packages` and sobelow SHALL take
their units from the same pool.

#### Scenario: memory binds before the CPU {#testing/FR-901/S1}
- **WHEN** the budget is computed for 14 CPUs, 9 GB available, a 2 GB reserve and lanes that peak at 1.5 GB
- **THEN** it gives 4 lanes, says they are memory-bound, and gives each 5 of the 21 cases

#### Scenario: an env var pins the budget {#testing/FR-901/S2}
- **WHEN** the lane count is pinned to 2
- **THEN** the budget gives 2 lanes whatever the machine reports, and says they are pinned

#### Scenario: a unit waits for free memory {#testing/FR-901/S3}
- **WHEN** one unit runs and live free memory is below the reserve plus the next unit's cost
- **THEN** the next unit waits until memory frees or the running unit ends

#### Scenario: a busy CPU bounds by its idle share {#testing/FR-901/S4}
- **WHEN** the budget is computed for 14 CPUs half idle and memory to spare
- **THEN** it counts 7 idle schedulers, 10 cases, and 2 lanes

### Requirement: `testing/FR-902` — every test lane passes its share of the cases

Every `mix test` lane the runner starts SHALL pass `--max-cases`, its own or
the budget's share, so the lanes that run at once add up to the budget's
cases.

#### Scenario: a single lane carries the cap {#testing/FR-902/S1}
- **WHEN** a table's `:single` lanes are run
- **THEN** each lane's command carries `--max-cases`, and the shares of the lanes at once add up to at most the budget's cases

### Requirement: `testing/FR-903` — a seed-repeat run holds a unit per test VM and compiles once

Each seeded `mix test` run of `package_repeat` and `product_repeat` SHALL
hold a unit of the shared pool, and a directory SHALL compile once per repeat
step.

#### Scenario: many changed packages stay within the pool {#testing/FR-903/S1}
- **WHEN** `package_repeat` runs over six changed packages with three seeds each and a pool of two units
- **THEN** no more than two `mix test` processes run at any moment

### Requirement: `testing/FR-904` — a runaway test VM is stopped and named

The lane runner SHALL sample the resident memory of each OS process it starts
and of that process's children, and SHALL kill one whose total passes a cap
(`GATEHOUSE_LANE_RSS_CAP`, default 4 GB). The lane SHALL fail with a message
naming the lane, its peak and the cap. The run SHALL record each lane's peak
for the budget.

#### Scenario: a lane over the cap fails naming it {#testing/FR-904/S1}
- **WHEN** a lane's process grows past a 100 MB cap
- **THEN** it is killed and the run fails naming the lane, its peak and the cap

### Requirement: `testing/FR-905` — a test run leaves the checkout as it found it

A lane run SHALL compare `git status --porcelain --ignored` before and after
and fail naming each new path, build output and ExUnit `tmp/` roots aside. It
SHALL fail on a symlink made during the run under a lane's `tmp/` that points
into the checkout, and remove an older one, reporting it.

#### Scenario: a stray file fails the run {#testing/FR-905/S1}
- **WHEN** a lane writes a new file into the checkout outside `tmp/` and `_build/`
- **THEN** the run fails naming that path

#### Scenario: a link back into the checkout fails the run {#testing/FR-905/S2}
- **WHEN** a lane leaves a symlink under its `tmp/` pointing at the checkout root
- **THEN** the run fails naming the link

### Requirement: `testing/FR-906` — a test database server of a run's own stays small

A test database server started for one run SHALL get a tmpfs of at most
1.5 GB, smaller when the Docker VM is small, and 128 MB of shared memory. The
machine-global lane SHALL split into at most two partitions, each with a
server of its own.

#### Scenario: an own server's docker args carry the small tmpfs {#testing/FR-906/S1}
- **WHEN** the docker arguments of a run's own server are built
- **THEN** the tmpfs is at most 1.5 GB and the shm is 128 MB

### Requirement: `testing/FR-907` — a test builds a linked tree outside the checkout

A test that links files into a tree SHALL build that tree under the system
temp directory and remove it when it ends. A test-hygiene row SHALL refuse a
new `File.ln_s` or `File.ln_s!` in a test file the `link` seam does not list
with its reason.

#### Scenario: a new link in a test fails the rule {#testing/FR-907/S1}
- **WHEN** a test file the `link` seam does not list gains a `File.ln_s!` call
- **THEN** the rule names its file and line and the replacement

### Requirement: `testing/FR-908` — child VMs of a gate do not busy-wait

The gate and lane runners SHALL start every child VM with scheduler
busy-wait off (`+sbwt none +sbwtdcpu none +sbwtdio none` in `ERL_AFLAGS`)
and SHALL set `MIX_OS_DEPS_COMPILE_PARTITION_COUNT` to the budget's units,
keeping a value the operator already set. Releases SHALL NOT carry either.

#### Scenario: child env set, operator value kept {#testing/FR-908/S1}
- **WHEN** the runner exports the child env with `ERL_AFLAGS` already set and no partition count, then again with a partition count set
- **THEN** the busy-wait flags are appended once, the partition count is the budget's units the first time and the operator's the second

### Requirement: `testing/FR-909` — a worktree reuses the main checkout's dependency builds

When a package lane's test build lacks a Hex dependency that no sibling
package has built, and the root is a linked git worktree, the lane runner
SHALL seed it from the main checkout's package builds by copy-on-write
clone, never by symlink.

#### Scenario: a linked worktree seeds from the main checkout {#testing/FR-909/S1}
- **WHEN** the main checkout has a package built with a dependency and the worktree's package has none
- **THEN** seeding gives the worktree's package that dependency's build
