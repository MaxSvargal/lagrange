## ADDED Requirements

### Requirement: `gates/FR-056` - a machine admits every gate run through one seat with a CPU and a memory capacity

A machine SHALL admit gate runs through one compiled `Gatehouse.Seat`,
shared by every product and worktree on it, whose capacity has a CPU
dimension and a memory dimension read from the machine's settings. A
run SHALL be admitted only when its CPU weight and its memory fit both
remaining dimensions, its memory being the median measured peak of its
last three runs of that rung times 1.5, rounded up to 0.5 GiB, or the
declared default until three runs are measured. A holder SHALL hold its
share as a listening loopback port its own process owns, so the kernel
frees the share when that process dies, with no daemon. The seat SHALL
refuse a second run from a worktree that already holds or waits,
naming the first run's id, and SHALL give each run a log file named by
its run id.

#### Scenario: memory decides admission {#gates/FR-056/S1}
- **GIVEN** a seat of 8 CPUs and 16 GiB, one holder measured at 10 GiB, and a waiting run measured at 8 GiB with free CPU
- **WHEN** the waiter asks for a share
- **THEN** it waits, and `mix gatehouse.heavy status` names memory as the dimension that does not fit

#### Scenario: two products, one seat {#gates/FR-056/S2}
- **GIVEN** two product checkouts on one machine and a seat with room for one heavy run
- **WHEN** each starts `mix prepush`
- **THEN** one holds and the other waits, both naming the same seat

#### Scenario: a dead holder frees its share {#gates/FR-056/S3}
- **GIVEN** a holder process killed with `SIGKILL`
- **WHEN** the next waiter asks
- **THEN** it is admitted without any cleanup step

#### Scenario: one run per worktree {#gates/FR-056/S4}
- **GIVEN** a worktree with a queued run `r1`
- **WHEN** a second `mix prepush` starts there
- **THEN** it exits 1 naming `r1` and `mix gatehouse.heavy cancel r1`

#### Scenario: an unmeasured rung {#gates/FR-056/S5}
- **GIVEN** a rung with two measured runs and the declared default of 6 GiB
- **WHEN** a third run asks for a share
- **THEN** it reserves 6 GiB, and after its run the median of three sets the next reservation

### Requirement: `gates/FR-057` - every waiting run waits in one queue in arrival order and can see why

Every run that waits on a machine SHALL wait in the one ticket queue of
`testing/FR-1239`, and no other wait list SHALL exist on that machine. A
freed share SHALL go to the earliest waiter it fits, and a waiter older
than the declared starvation age SHALL be admitted before any later
waiter. A waiter whose process is gone SHALL leave the queue without
holding up those behind it. `mix gatehouse.heavy status` SHALL print
each waiter's place, the share it needs, each holder it waits on with
its run id and age, and the dimension that does not fit.

#### Scenario: arrival order {#gates/FR-057/S1}
- **GIVEN** waiters `a`, `b`, `c` queued in that order, all of the same size
- **WHEN** two shares free one after the other
- **THEN** `a` and then `b` are admitted

#### Scenario: a big waiter is not starved {#gates/FR-057/S2}
- **GIVEN** a large waiter older than the starvation age and a small later waiter that fits now
- **WHEN** a share frees that fits only the small one
- **THEN** the small one is not admitted, and the large one runs as soon as it fits

#### Scenario: a gone waiter {#gates/FR-057/S3}
- **GIVEN** waiters `a` and `b`, and `a`'s process killed
- **WHEN** a share frees
- **THEN** `b` is admitted

#### Scenario: why a run waits {#gates/FR-057/S4}
- **GIVEN** one holder `r1` and one waiter
- **WHEN** `mix gatehouse.heavy status` runs
- **THEN** it prints the waiter's place `1`, its share, `r1` with its age, and the dimension that does not fit

### Requirement: `gates/FR-058` - admission before the compile ships as an installed archive

The admission that runs before a gate's dependencies compile SHALL ship
as the Mix archive `gatehouse_seat`, installed at the pinned version
through `mise.toml`, whose task `gatehouse.door <rung>` takes the
rung's share in the calling Mix process and returns. A rung alias SHALL
be `["gatehouse.door <rung>", "gatehouse.run <rung>"]` for a rung whose
`seat:` is set, and `mix gatehouse.ladder --check` SHALL accept that
form and SHALL report a `mix.exs` that loads gate code with
`Code.require_file`, naming the line. The door SHALL read the resolved
settings of `declare-gatehouse-settings-in-one-schema` and SHALL NOT
evaluate `.gatehouse.exs`. Without the archive, or with one at another
version, the door SHALL print one warning naming `mise install` and the
alias SHALL go on unseated, so no push or gate fails for it.

#### Scenario: admitted before the compile {#gates/FR-058/S1}
- **GIVEN** a product with a stale `_build` and the seat full
- **WHEN** `mix precommit` runs
- **THEN** it waits before any dependency compiles, and compiles once admitted

#### Scenario: a require_file in mix.exs {#gates/FR-058/S2}
- **GIVEN** a `mix.exs` whose first line is `Code.require_file("deps/gatehouse/priv/mix/gate_slot.exs", __DIR__)`
- **WHEN** `mix gatehouse.ladder --check` runs
- **THEN** it exits 1 naming `mix.exs:1`

#### Scenario: the archive is missing {#gates/FR-058/S3}
- **GIVEN** a Mix home without `gatehouse_seat`
- **WHEN** `mix precommit` runs
- **THEN** it prints one warning naming `mise install`, runs every step unseated and exits 0

### Requirement: `gates/FR-059` - a heavy rung is enqueue plus wait

A rung with `seat: :heavy` SHALL enqueue a ticket and wait on it by id
(`testing/FR-1240`), and SHALL start only when the ticket is admitted,
on the target the router chose. `mix <rung>` and `mix gatehouse.heavy
enqueue <rung>` followed by `mix gatehouse.heavy wait <id>` SHALL make
the same run with the same verdict. A wait ended by the caller's
timeout or signal SHALL leave the ticket queued, and a later `wait <id>`
SHALL attach to it. A rung with `seat: :light` SHALL take a light share
without a ticket.

#### Scenario: the alias is enqueue plus wait {#gates/FR-059/S1}
- **GIVEN** a free seat
- **WHEN** `mix prepush` runs
- **THEN** `mix gatehouse.heavy status` shows its ticket from enqueue to done, and its verdict equals that of `enqueue prepush` plus `wait`

#### Scenario: a killed waiter {#gates/FR-059/S2}
- **GIVEN** `mix prepush` queued as `r2` behind a holder
- **WHEN** the caller's shell kills it with `SIGTERM` and then runs `mix gatehouse.heavy wait r2`
- **THEN** `r2` keeps its place, and the wait returns `r2`'s verdict

#### Scenario: a light rung {#gates/FR-059/S3}
- **GIVEN** a heavy holder and a free light share
- **WHEN** `mix precommit` runs
- **THEN** it starts at once and makes no ticket

### Requirement: `gates/FR-060` - offload and hand-back are routing targets of the one queue

The places a run may go SHALL be declared under `seat: [targets:]` as
`local` or `host: <name>`, and the router of `testing/FR-1347` SHALL
choose among them for every queued run whose rung sets `seat: :heavy`
or `offload: true`. An offloaded light run and the hand-back's heavy
tiers SHALL be queued runs routed to a host target, with no transport
of their own. A target that does not answer SHALL be passed over and
named in the run's route line. The host's prepush and lane-gate scripts
SHALL only call `mix gatehouse.heavy` and SHALL hold no queue, supersede
or wait logic of their own.

#### Scenario: an offloaded precommit is a queued run {#gates/FR-060/S1}
- **GIVEN** targets `local` and `host: loop`, `precommit` with `offload: true`, and a saturated local seat
- **WHEN** `mix precommit` runs
- **THEN** its ticket is routed to `loop`, and `mix gatehouse.heavy status` on `loop` lists it

#### Scenario: the hand-back uses the same queue {#gates/FR-060/S2}
- **GIVEN** the same targets
- **WHEN** `mix gatehouse.handback` sends its heavy tiers
- **THEN** they appear as one ticket in `loop`'s queue

#### Scenario: a silent target {#gates/FR-060/S3}
- **GIVEN** `host: loop` not answering
- **WHEN** `mix prepush` is routed
- **THEN** it runs on `local`, and its route line names `loop` as passed over

#### Scenario: the host scripts are callers {#gates/FR-060/S4}
- **GIVEN** the host role's prepush and lane-gate scripts
- **WHEN** the role's source test reads them
- **THEN** each queue, wait or cancel goes through `mix gatehouse.heavy`, and neither keeps a queue file of its own

## REMOVED Requirements

### Requirement: `testing/FR-1181` - gate runs on one machine take a slot from one pool

**Reason**: the slot pool of `Gatehouse.GateSlot`, loaded from `priv/mix/gate_slot.exs`, is one of the admission mechanisms the seat replaces.

**Migration**: `gates/FR-056` (one seat with a CPU and a memory capacity) and `gates/FR-058` (admission before the compile from an installed archive).
