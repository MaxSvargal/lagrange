## ADDED Requirements

### Requirement: `testing/FR-1346` - a seat reports its load, its queue and its measured durations

Every heavy-run ticket SHALL carry a gate kind: `prepush` for `mix prepush`,
`step:NAME` for `mix gatehouse.step NAME`, else the command's first two
words. Each run that ends SHALL append one row to the seat's duration
history with its kind, its seconds from admission to exit, its exit code and
the highest one-minute load sampled while it ran. A seat's duration for a
kind SHALL be the median of the last 5 rows of that kind that exited 0; with
fewer than 3 such rows it SHALL be the median of the last 5 passed `gate_run`
events of that gate on the seat, and with none it SHALL be unknown.

`mix gatehouse.heavy seat [--json]` SHALL print the seat's name, its CPUs
(on Linux the lower of the online CPUs and the cgroup's `cpu.max`), its
one-minute load, its load ceiling (`testing/FR-1348`), each held run with its
kind and elapsed seconds, each queued run in admission order with its kind,
and the duration and sample count of every kind it has recorded. It SHALL
take no seat and start no run.

#### Scenario: the duration is the seat's own median {#testing/FR-1346/S1}
- **GIVEN** a seat whose history holds 6 green `prepush` rows of 700, 760, 780, 790, 800 and 5000 s, newest last, and one red row of 30 s
- **WHEN** `seat --json` runs
- **THEN** it reports `prepush` at 790 s over 5 samples

#### Scenario: a cold kind falls back to gate runs {#testing/FR-1346/S2}
- **GIVEN** a seat with 1 green `prepush` row and 4 passed `gate_run` events of `prepush` at 6000 to 6800 s
- **WHEN** `seat --json` runs
- **THEN** it reports `prepush` at the median of the 4 events, marked as read from gate runs

#### Scenario: the report holds the queue and the load {#testing/FR-1346/S3}
- **GIVEN** one held `prepush` run started 300 s ago, two queued runs, a load reading of 30 and 14 CPUs
- **WHEN** `seat --json` runs
- **THEN** it reports 14 CPUs, load 30, ceiling 21, the held run with 300 s elapsed and both queued runs in order, and no seat record changed

### Requirement: `testing/FR-1347` - a heavy run starts on the seat that finishes it first

When `.gatehouse.exs` names more than one seat (`heavy: [seats:]`), the
admitter SHALL route the run at the head of the local queue, at the moment it
is admissible, to the seat with the lowest expected finish time. A seat's
expected finish time SHALL be the time until one of its heavy seats frees,
found by placing its held runs (their duration less their elapsed time, at
least 60 s) and its queued runs (their duration) in order onto its heavy
seats, plus the run's duration on that seat, plus for a remote seat the
median transport seconds of its last 5 routed runs. A seat that does not
answer within 20 s, that cannot run the kind, or that is over its ceiling
while another seat is under its own, SHALL not be chosen. A seat whose
duration for the kind is unknown SHALL be chosen only when no seat has a
known one, and then the local seat SHALL be chosen. Ties SHALL go to the
local seat.

A run routed to a remote seat SHALL stay a ticket in the local queue, state
`routed` with the seat's name, whose log is the remote run's output and whose
exit is the remote run's status; `wait`, `status` and `cancel` SHALL treat it
as a local run. Each routing decision SHALL be one line in the run's log
naming every seat's expected finish time and the inputs it came from.

#### Scenario: the faster seat wins although busy {#testing/FR-1347/S1}
- **GIVEN** the local seat with one heavy seat held by a `prepush` run 200 s into a 790 s median, and a remote seat idle with a `prepush` median of 6660 s
- **WHEN** a `prepush` reaches the head of the local queue
- **THEN** it waits for the local seat, and its log names 1380 s local against 6660 s plus transport remote

#### Scenario: the remote seat wins when it finishes first {#testing/FR-1347/S2}
- **GIVEN** the local seat with three queued `prepush` runs ahead at 790 s each and one held run, and a remote seat idle at 1500 s with 40 s of transport
- **WHEN** the next `prepush` is admissible
- **THEN** it is `routed` to the remote seat, and `wait ID` exits with the remote run's status after its output

#### Scenario: an unanswering seat is skipped {#testing/FR-1347/S3}
- **GIVEN** a remote seat whose report does not answer within 20 s
- **WHEN** a run reaches the head of the local queue
- **THEN** it is placed by the local seat alone, and its log names the remote seat as not answering

#### Scenario: no history routes locally {#testing/FR-1347/S4}
- **GIVEN** no seat with a known duration for kind `step:sobelow`
- **WHEN** such a run reaches the head of the queue
- **THEN** it runs on the local seat

### Requirement: `testing/FR-1348` - a seat admits heavy work only under its load ceiling

A seat SHALL read its load per CPU once when its admitter or gate starts,
from `heavy: [load_per_cpu:]` in `.gatehouse.exs`, else
`GATEHOUSE_LOAD_PER_CPU`, else 1.5, and its ceiling SHALL be that times its
CPUs. A seat SHALL admit a heavy run only while its one-minute load is under
its ceiling; over it, the run SHALL stay queued or be routed
(`testing/FR-1347`), and `status` SHALL show `waiting: load L over ceiling
C`. A seat that holds no heavy run and that no other seat could take the run
from SHALL still wait, and SHALL admit the run once the load falls under the
ceiling.

The gate slot pool of a machine (`testing/FR-1181`) SHALL hand out a new slot
only while the load is under the same ceiling, unless no slot of the pool is
held. The precommit offload of `testing/FR-1247` SHALL move a run when the
load is over the ceiling, in place of over the CPU count.

#### Scenario: over the ceiling a run waits {#testing/FR-1348/S1}
- **GIVEN** a seat of 14 CPUs at load 40 with load per CPU 1.5, one free heavy seat and one queued run, and no other seat
- **WHEN** the admitter passes
- **THEN** the run stays queued, `status` shows `waiting: load 40 over ceiling 21`, and the run starts on the first pass after the load reads 20

#### Scenario: the ceiling is read at start {#testing/FR-1348/S2}
- **GIVEN** `heavy: [load_per_cpu: 2.0]` in `.gatehouse.exs` and `GATEHOUSE_LOAD_PER_CPU=1.0`
- **WHEN** a seat of 16 CPUs reports itself
- **THEN** its ceiling is 32

#### Scenario: gate slots stop at the ceiling {#testing/FR-1348/S3}
- **GIVEN** a machine at load 25 with ceiling 21, one gate slot held and two free
- **WHEN** a lane's precommit asks for a slot
- **THEN** it takes none and, with a loop host, moves there naming the load and the ceiling; with no slot held it takes one

### Requirement: `testing/FR-1349` - a step that failed on an overloaded seat reruns once on the less loaded seat

A gate SHALL sample the one-minute load at least every 15 s while it runs
and SHALL record, for each step, the highest load sampled between its start
and its end, in its result and its `gate_step` event beside the seat's
ceiling. A step that ended failed, not blocked, with that load over the
ceiling SHALL run once more, alone, through `mix gatehouse.step NAME --all`
on the same tree, on the seat with the lowest load per ceiling among the
seats under their ceiling, the seat it failed on included, before the gate
reports it. When the rerun passes, the step SHALL be reported `ENVIRONMENT
(overload)` with the seat, load and seconds of both runs, a `step_overload`
event SHALL be written, and the step SHALL not fail the gate or keep it from
recording its pass. When the rerun fails, the step SHALL be failed and its
message SHALL hold both outputs. When no seat is under its ceiling within 10
minutes, the step SHALL be failed with a line naming each seat's load and
ceiling. A step SHALL rerun at most once per gate run, and a passed or
blocked step SHALL never rerun.

#### Scenario: an overload red reruns green {#testing/FR-1349/S1}
- **GIVEN** a prepush on the local seat whose `sobelow` step fails at a highest load of 52 against ceiling 21, and a remote seat at load 6 against 24
- **WHEN** the step ends
- **THEN** `sobelow` reruns once on the remote seat, passes, is reported `ENVIRONMENT (overload)` with both loads and durations, a `step_overload` event is written and the gate passes

#### Scenario: an overload red that is red again {#testing/FR-1349/S2}
- **GIVEN** the step of S1 failing on the remote seat too
- **WHEN** the rerun ends
- **THEN** the step is failed with both outputs and the gate fails

#### Scenario: a calm red does not rerun {#testing/FR-1349/S3}
- **GIVEN** a step that fails at a highest load of 12 against ceiling 21
- **WHEN** it ends
- **THEN** it is failed at once and no rerun starts

### Requirement: `testing/FR-1350` - no seat idles while the other holds a queue it would finish first

A seat that can reach the others (the Mac seat) SHALL run a pull pass at each
admitter pass and at least every 2 minutes while any remote seat it names
holds a queued run. The pass SHALL take, in the remote queue's order, each
queued run of this repository that carries a branch and a sha the local
clone can fetch, whose expected finish time (`testing/FR-1347`) is lower on
the local seat, while the local seat has a free heavy seat under its ceiling.
It SHALL claim the run on the remote seat, which marks the ticket `claimed`
by this seat under a lease of 5 minutes that the puller renews every minute,
run it locally on that sha in a worktree of its own, and settle the remote
ticket with the exit code and the log, which ends it there; a passing run of
a gate SHALL record its pass on the remote seat as an imported pass
(`testing/FR-1111`) naming this seat. A claim whose lease lapsed SHALL return
the ticket to `queued` at its first place, and a settle after that SHALL be
refused. A waiter on the remote ticket SHALL see the settled exit.

#### Scenario: the idle Mac takes dev1's queue head {#testing/FR-1350/S1}
- **GIVEN** a remote seat with both heavy seats held and one queued `prepush` of branch B at sha S, expected 4000 s there, and an idle local seat under its ceiling at 790 s
- **WHEN** the pull pass runs
- **THEN** the remote ticket is `claimed` by the local seat, the run starts locally on S, and when it exits 0 the remote ticket ends with exit 0, its log and an imported pass of S

#### Scenario: a lapsed lease returns the run {#testing/FR-1350/S2}
- **GIVEN** a remote ticket claimed by a puller that stopped renewing 6 minutes ago
- **WHEN** the remote admitter passes
- **THEN** the ticket is `queued` again in its first place, and a later settle from that puller exits non-zero naming the lapsed lease

#### Scenario: a slower local seat does not pull {#testing/FR-1350/S3}
- **GIVEN** a remote queued run expected to finish there in 900 s and 1500 s on the local seat
- **WHEN** the pull pass runs
- **THEN** it claims nothing

### Requirement: `testing/FR-1353` - a heavy run never waits its turn on the wrong toolchain

`mix gatehouse.heavy enqueue`, and a bare `mix gatehouse.heavy -- COMMAND`,
SHALL run the toolchain check of the gate preflight (`testing/FR-1236`), each
pin of the `mise.toml` of the run's root against what the enqueuer resolves,
before it takes a ticket. A gap SHALL refuse the enqueue with exit 75, a line
per gap naming the fix `mise exec --`, and no ticket. The runner SHALL start
an admitted run under `mise exec --` where `mise` is on its PATH, so the run
gets the pins of its directory whatever PATH the enqueuer had.

#### Scenario: an enqueuer on other pins is refused at once {#testing/FR-1353/S1}
- **GIVEN** a `mise.toml` pinning an elixir the enqueuer does not run
- **WHEN** it enqueues a run
- **THEN** the enqueue exits 75 naming both versions and the fix `mise exec --`, and the queue holds no ticket

#### Scenario: a queued run starts under mise exec {#testing/FR-1353/S2}
- **GIVEN** `mise` on the runner's PATH
- **WHEN** a queued run is admitted
- **THEN** its command runs through `mise exec --` and its exit is the run's
