## ADDED Requirements

### Requirement: `sandbox/FR-106` — an environment the platform stops tells the people who asked, once per stop

When a sandbox stops, every person holding an enabled preference for the subject
on that environment's project SHALL be mailed, once for that stop.

The idle sweep stops
environments on the platform's clock, without anybody asking it to, and a
builder whose preview has gone cold otherwise has no way to learn that it was
taken away rather than broken. A stop somebody performed deliberately produces
the same mail.

**Exactly-once here is not a database constraint and MUST NOT be presented as
one.** The transition that marks a sandbox stopped is reachable from any state
and the registry declares no state machine over it, so nothing in the schema
prevents a second stop of an already-stopped sandbox from looking like a fresh
one. The rule this requirement imposes on top of that is observable and
testable: a stop of a sandbox that has already stopped — which the lifecycle
reports as success — MUST mail nobody, and two stops racing over one sandbox
MUST produce one mail between them.

Notifying MUST NOT be able to fail a stop. A sandbox the platform has decided to
stop is stopped whether or not anybody can be told, for the reason the stop
itself is recorded even when its operation record cannot be written.

The mail MUST identify the environment and its project, and MUST NOT carry the
sandbox's logs or any part of what ran inside it.

#### Scenario: a stopped environment reaches the people who asked {#sandbox/FR-106/S1}
- **WHEN** a sandbox stops, whether swept for idleness or stopped deliberately
- **THEN** each person holding an enabled preference for that environment's
  project is mailed once
- **AND** the mail names the preference that produced it and leads to the
  surface holding it

#### Scenario: a stop that is not a stop {#sandbox/FR-106/S2}
- **WHEN** a sandbox that has already stopped is stopped again
- **THEN** nobody is mailed
- **AND** when two stops of one sandbox race, one mail is sent, not two

### Requirement: `sandbox/FR-001` — a failed provisioning step releases what it acquired

Data-store provisioning acquires a maintenance-database connection (held by an owner
process) before running DDL. Every exit path — success, DDL failure, role failure —
MUST release that connection and stop the owner. A failed `CREATE DATABASE` or
`CREATE ROLE` that strands a live connection converts each provisioning failure into a
permanently consumed connection slot on the maintenance database, which is a
denial-of-service against future provisioning. The same rule applies to rotation and
any other maintenance operation that opens a connection.

#### Scenario: a failed DDL leaves no connection behind {#sandbox/FR-001/S1}

- **WHEN** database or role creation fails during sandbox provisioning
- **THEN** the maintenance connection is closed and its owner process stopped
- **AND** the failure is returned to the caller unchanged

### Requirement: `sandbox/FR-227` — a tenant store can be captured and put back

A tenant's logical database SHALL be capturable to a durable artifact, and a
store SHALL be restorable from one. One store per sandbox already
(`013-FR-007`, `013-FR-008`), so the unit of capture is unambiguous.

Capture SHALL be logical rather than physical. A per-sandbox logical database is
what exists; a filesystem or volume snapshot would capture every tenant sharing
the cluster, which is a tenant-isolation failure dressed as a backup.

Capture SHALL NOT require taking the store offline. An offline capture would
make every publish an outage, which is the outcome the publish pipeline exists
to avoid.

#### Scenario: a store is captured while it serves {#sandbox/FR-227/S1}

- **WHEN** a capture is taken of a tenant store that is serving requests
- **THEN** a durable artifact of that store's contents exists
- **AND** the store was not taken offline for it

#### Scenario: a captured store is put back {#sandbox/FR-227/S2}

- **WHEN** a store is restored from a completed capture
- **THEN** the store holds what the capture held
- **AND** anything created in the store after the capture -- a table, a column
  -- is gone

#### Scenario: a restore can itself be undone {#sandbox/FR-227/S3}

- **WHEN** a store is restored
- **THEN** the store as it was immediately before the restore was captured
  first, and that capture completed before anything was overwritten
- **AND** restoring that capture puts the store back to where it was before
  the first restore

A restore to the wrong point is an operator mistake made under pressure, after a
bad publish, which is when mistakes are made. It MUST be as recoverable as the
publish it was undoing.

### Requirement: `sandbox/FR-228` — a snapshot is a row, not a file somebody hopes exists

Every capture SHALL be recorded as a row stating which store it captured, when,
at what size, and whether the capture completed. The recorded row, not the
success of a code path, is what a restore is permitted against.

This follows `Axonn.Hosting.OrphanedStore`, whose whole existence is that a
ledger rather than a code path is what gates an irreversible database operation.

#### Scenario: a capture that completed is recorded as such {#sandbox/FR-228/S1}

- **WHEN** a capture finishes
- **THEN** a row names the store, the moment, the size, and that it completed

#### Scenario: a capture that died leaves a row saying so {#sandbox/FR-228/S2}

- **WHEN** a capture is interrupted before it finishes
- **THEN** the row for it does not state completion

### Requirement: `sandbox/FR-230` — retention is bounded and stated

Snapshots SHALL be kept per environment to a declared depth and reaped past it,
in the sweep `Axonn.Hosting.ReapStorage` already runs rather than under a second
scheduler.

Evidence: [2026-09-21-snapshot-a-tenant-store-before-migrating-it](../../changes/archive/2026-09-21-snapshot-a-tenant-store-before-migrating-it/specs/sandbox/spec.md).

#### Scenario: snapshots past the declared depth are reaped {#sandbox/FR-230/S1}

- **WHEN** an environment holds more snapshots than its declared depth
- **THEN** the sweep reaps the excess, oldest first
- **AND** the declared depth is readable rather than implicit in the reaper

#### Scenario: one environment's captures never reap another's {#sandbox/FR-230/S2}

- **WHEN** one environment has published many times and another once
- **THEN** the other environment keeps its one capture

#### Scenario: captures that will never complete are reaped too {#sandbox/FR-230/S3}

- **WHEN** a capture failed, or has been `capturing` for longer than any
  capture could still be running
- **THEN** the sweep removes its partial file and marks it reaped
- **AND** a capture that may still be running is left alone

### Requirement: `sandbox/FR-231` — a failed capture stops what asked for it

A publish whose pre-migration capture did not complete SHALL NOT proceed to
apply migrations.

`002-SC-034`
forbids asking the customer to make an infrastructure decision, so there is no
human in the loop to overrule the refusal at the moment it is made.

#### Scenario: a publish stops when its capture did not complete {#sandbox/FR-231/S1}

- **WHEN** a publish takes a pre-migration capture and the capture does not
  complete
- **THEN** the publish does not apply migrations
- **AND** it reports that the capture, not the migration, is what stopped it

### Requirement: `sandbox/FR-234` — a project's application reaches the platform's defaults and the hosts granted to it, and a grant applies to the running app

The hosts a project's application may reach SHALL be the platform's default list, together with the project's **grants**. A grant names a host and a port, and records its source:

- `build`: a blueprint the project was built from, or the application's own declaration, declares it (`build-from-a-blueprint`, `sandbox/FR-246`);
- `agent`: the coder declared it, or the running application was refused it, and no builder revoked it (`agents/FR-242`, `sandbox/FR-236`);
- `person`: a builder of the project granted it from settings (`studio/FR-245`).

A host the platform refuses for every environment SHALL be refused when it is granted, with the reason; it SHALL NOT be accepted and then dropped. Those hosts are loopback, private, link-local, shared, reserved, multicast, cloud-metadata or the platform's own aliases, and any address embedding one of them.

Granting or revoking SHALL take effect on the project's running application without restarting it, within ten seconds, on a mechanism that enforces egress. Connections already open SHALL NOT be cut by a revoke. An application started later SHALL start with the project's current grants.

A builder MAY revoke a grant whose source is `person` or `agent`. A `build` grant SHALL NOT be revocable while the project is built from the blueprint or declaration that declares it.

#### Scenario: a grant reaches the running app {#sandbox/FR-234/S1}

- **WHEN** a project's application is running and a builder grants `api.sendgrid.com:443`
- **THEN** within ten seconds, a connection from the application to `api.sendgrid.com:443` succeeds, with no restart
- **AND** a connection to a host neither granted nor on the defaults still fails at the sandbox's boundary

#### Scenario: a refused host is refused when granted {#sandbox/FR-234/S2}

- **WHEN** a builder grants `169.254.169.254:80`
- **THEN** the grant is refused, naming cloud metadata as the reason
- **AND** the project's grants are unchanged

#### Scenario: a revoke applies to the running app {#sandbox/FR-234/S3}

- **WHEN** a builder revokes a grant while the application runs
- **THEN** within ten seconds, a new connection to that host fails at the sandbox's boundary

### Requirement: `sandbox/FR-250` — a request-activity scrape that failed holds the idle sweep until one completes

The idle sweep SHALL stop no sandbox while the most recent attempt at the request-activity scrape has failed after the last completed pass: the proxy could not be read, or its answer could not be used. The hold SHALL last until a later pass completes, whatever the age and verdict of the pass before it, and the sweep SHALL say it refused because of the failed attempt, not that it found nothing idle. A pass that failed and then completed on its retry SHALL NOT hold the sweep.

#### Scenario: a failed attempt after an authoritative pass stops nothing {#sandbox/FR-250/S1}

- **WHEN** an on-demand sandbox is idle past its timeout, the last completed scrape pass is authoritative and inside the staleness window, and a later scrape attempt failed
- **THEN** the sweep stops no sandbox and the sandbox stays running
- **AND** it records a refusal naming the failed attempt, and no sweep result

#### Scenario: the next completed pass lifts the hold {#sandbox/FR-250/S2}

- **WHEN** a scrape pass completes after that failed attempt
- **THEN** the next sweep selects the idle sandbox as it did before the failure

### Requirement: `sandbox/FR-251` — hosting records an attachment and releases it on detach

Hosting SHALL record, for each holder that attaches to an environment's
sandbox, one attachment: the holder's opaque reference, the organization,
the environment, the sandbox reference, whether the holder provisioned the
sandbox, the application's commit and applied migrations before the
holder, and what a failure restores. When the holder detaches, hosting
SHALL release a sandbox the holder provisioned, record when, and retry a
failed release with a bounded number of attempts, keeping the last
failure's reason for an operator. A sandbox the holder did not provision
SHALL be left running. An environment SHALL have at most one attached
holder: a second attach to it SHALL be refused until the first detaches,
and hosting SHALL answer which holder occupies an environment. Hosting
SHALL NOT read or name the holder's module or table.

#### Scenario: a detached attachment is released by the sweep {#sandbox/FR-251/S1}
- **WHEN** a holder that provisioned its sandbox detaches
- **THEN** the next sweep releases the sandbox and sets `released_at`

#### Scenario: a sandbox someone else provisioned is left running {#sandbox/FR-251/S2}
- **WHEN** a holder that attached to another holder's sandbox detaches
- **THEN** the sandbox is not torn down
- **AND** the attachment's `released_at` is set

#### Scenario: a failing release is retried, then left for an operator {#sandbox/FR-251/S3}
- **WHEN** releasing a detached attachment fails on every attempt
- **THEN** the sweep stops selecting it once the attempts reach the limit
- **AND** the attachment keeps the last failure's reason

#### Scenario: hosting names no engine module {#sandbox/FR-251/S4}
- **WHEN** the attachment, its changes and its sweep are read
- **THEN** none names a module under `Lagrange.Engine`, `Axonn.Build` or `Axonn.Design`

#### Scenario: an environment holds one attached holder {#sandbox/FR-251/S5}
- **WHEN** a second holder attaches to an environment whose first holder is still attached
- **THEN** the attach is refused with "this environment already has a run in progress" and the occupant is still the first holder
- **AND** once the first holder detaches, the second attaches and becomes the occupant

### Requirement: `sandbox/FR-259` — a repair holds its lock with no transaction open

A repair or rebuild of one sandbox SHALL be serialized across nodes by a
session-level advisory lock on that sandbox, and SHALL run with no
database transaction open, so a start that takes minutes holds no snapshot
and no transaction. The lock SHALL be released when the work returns,
raises, or its process dies.

#### Scenario: a repair runs outside a transaction {#sandbox/FR-259/S1}
- **WHEN** work runs under a sandbox's lock
- **THEN** no database transaction is open while it runs

#### Scenario: a second repair waits for the first {#sandbox/FR-259/S2}
- **WHEN** a second caller takes the same sandbox's lock while the first holds it
- **THEN** the second runs only after the first returned

#### Scenario: a raise releases the lock {#sandbox/FR-259/S3}
- **WHEN** work under a sandbox's lock raises
- **THEN** the next caller takes the lock at once

### Requirement: `sandbox/FR-283` — a browser run reserves room on the platform's host before it starts

A browser sandbox opened on a host with a placed mechanism SHALL reserve
its memory cap on the platform's own gateway before it starts. The
reservation SHALL be at most that gateway's total. It SHALL be released
when the run closes, when its start fails, or when the process that opened
it exits. When the gateway has no room, the run SHALL wait and start as
soon as a reservation fits. It SHALL fail only after the configured wait.

#### Scenario: a browser run lands on the local gateway {#sandbox/FR-283/S1}
- **GIVEN** a remote gateway with room and a local gateway of 2,487 MB
- **WHEN** a browser run with a 3,072 MB cap is admitted, and then closed
- **THEN** the local gateway reserves 2,487 MB and the remote one nothing, and the close returns it

#### Scenario: a browser run waits for room {#sandbox/FR-283/S2}
- **GIVEN** a local gateway with no room for a second run
- **WHEN** a second run is admitted, and then the first closes
- **THEN** the second run waits until the close, and then holds its reservation

### Requirement: `sandbox/FR-284` — a running sandbox whose application does not answer is started again until it does

For every running sandbox of a stack whose application the platform starts,
the platform SHALL check every minute that the application answers on the
address the edge dials. When it does not, and no build, publish or repair
holds the sandbox, the platform SHALL start the application if its process
is gone, and SHALL restart it if its process has run for 15 minutes without
answering. It SHALL wait longer after each consecutive failed start, up to
a 30-minute ceiling, and retry at that ceiling for as long as the sandbox
runs. A failed start of any cause, including a dependency fetch, a compile
or a timeout, SHALL count as one failure and SHALL NOT end the retries. Each
start and each failure SHALL be recorded against the sandbox under
`sandbox/FR-113`. An application that answers, whatever its status, SHALL
NOT be touched.

#### Scenario: a dead application is brought back {#sandbox/FR-284/S1}
- **GIVEN** a running sandbox whose application process has exited
- **WHEN** the next check runs
- **THEN** the application is started and answers on its address
- **AND** a repair record names the sandbox and the start

#### Scenario: a start that fails is tried again later {#sandbox/FR-284/S2}
- **GIVEN** a running sandbox whose application start fails twice and then succeeds
- **WHEN** the checks run
- **THEN** the second attempt waits longer than the first, the third attempt starts the application
- **AND** two failures and one start are recorded against the sandbox

#### Scenario: a serving application is left alone {#sandbox/FR-284/S3}
- **GIVEN** a running sandbox whose application answers, including with an error status
- **WHEN** the check runs
- **THEN** nothing is started or stopped

#### Scenario: a sandbox a build holds is left to the build {#sandbox/FR-284/S4}
- **GIVEN** a running sandbox whose application does not answer while a publish holds the sandbox
- **WHEN** the check runs
- **THEN** nothing is started, and the next check after the publish releases it acts

#### Scenario: a compile in progress is not interrupted {#sandbox/FR-284/S5}
- **GIVEN** an application process that started 5 minutes ago and is still compiling
- **WHEN** the check runs
- **THEN** nothing is started or stopped

### Requirement: `sandbox/FR-285` — the platform starts applications on one gateway a few at a time

Application starts the platform begins by itself, after a boot, from the
liveness check or to wake an idle site for a visitor, SHALL run at most a
configured number at once on each gateway, each counted until its
application answers or its start fails. The rest SHALL wait in order, a
visitor's wake ahead of liveness starts and liveness starts ahead of a boot
pass. A start a person is waiting on in the product, a publish, a proof or
a preview after a hand-off, SHALL NOT wait behind them. A visitor of a site
whose start waits SHALL be answered as starting, never as a failure.

#### Scenario: a boot with many applications does not start them all at once {#sandbox/FR-285/S1}
- **GIVEN** a limit of two and five sandboxes whose applications need starting after a platform boot
- **WHEN** the boot pass runs
- **THEN** no more than two applications are starting at any moment, and all five end up answering

#### Scenario: a visitor's site goes first {#sandbox/FR-285/S2}
- **GIVEN** a limit of one, a boot start running and three boot starts waiting
- **WHEN** a visitor requests an idle site
- **THEN** the idle site's start runs next, before the waiting boot starts

#### Scenario: a publish does not queue {#sandbox/FR-285/S3}
- **GIVEN** a limit of one and a boot start running
- **WHEN** a person publishes a site on the same gateway
- **THEN** the publish's start runs at once

### Requirement: `sandbox/FR-286` — an environment with nothing built answers that it is not published yet

A request for a hostname whose environment's workspace holds no application
SHALL be answered by the platform with a page saying the site is not
published yet, marked not to be indexed, and the platform SHALL NOT start or
restart an application for it. The first application written into the
workspace SHALL start through the normal publish path.

#### Scenario: a project that never built shows its placeholder {#sandbox/FR-286/S1}
- **GIVEN** a running sandbox whose workspace holds no `mix.exs`
- **WHEN** a visitor requests its hostname
- **THEN** the visitor receives the not-published-yet page and not a 502
- **AND** no application start is attempted

### Requirement: `sandbox/FR-291` — the operators hear once about a site that stays down, and once when it is back

When a sandbox's application has not answered for 30 minutes under
`sandbox/FR-284`, the platform SHALL notify the operators once for that
outage, naming the site, how long it has been down and the last failure
recorded, and SHALL notify them once more when it answers again. A site
with nothing built (`sandbox/FR-286`) SHALL NOT be notified.

#### Scenario: a long outage is posted once {#sandbox/FR-291/S1}
- **GIVEN** a sandbox whose application has failed every start for 30 minutes
- **WHEN** further checks run
- **THEN** the operators receive exactly one notice naming the site and the last failure

#### Scenario: recovery is posted once {#sandbox/FR-291/S2}
- **GIVEN** a site the operators were told is down
- **WHEN** its application answers
- **THEN** the operators receive one notice that it is back

### Requirement: `sandbox/FR-292` — an operator can end a gateway's drain

An operator SHALL be able to end the drain of a `:draining` gateway from
the admin console, returning it to `:available` and waking the starts that
wait for capacity. A drain SHALL otherwise persist across platform
restarts, and the console SHALL show a draining gateway as draining.

#### Scenario: ending a drain admits placements again {#sandbox/FR-292/S1}
- **GIVEN** a draining gateway with room and a start waiting for capacity
- **WHEN** an operator ends the drain
- **THEN** the gateway is available and the waiting sandbox is placed on it

### Requirement: `sandbox/FR-289` — a published site starts from a release built when it was published

Publishing a full-stack site SHALL build a production release of the
candidate in its slot after the compile succeeds, and starting or
restarting that slot SHALL run the release with the slot's environment,
without fetching dependencies or compiling. A release that does not build
SHALL NOT fail the publish: the slot SHALL be marked to start as it did
before releases, and the failure SHALL be logged for the operator.

#### Scenario: a published slot starts without Hex {#sandbox/FR-289/S1}
- **GIVEN** a site published with a release and no network route to Hex
- **WHEN** its slot is restarted
- **THEN** the site answers on its port, serves its digested assets, and no dependency fetch or compile ran

#### Scenario: a release that will not build still publishes {#sandbox/FR-289/S2}
- **GIVEN** a candidate that compiles but whose release build fails
- **WHEN** it is published
- **THEN** the publish succeeds, the slot starts from source, and the failure is logged

### Requirement: `sandbox/FR-290` — a start that fetches dependencies tries the prebuilt set first

A sandbox start that fetches dependencies SHALL first resolve them offline
against the dependencies already in the workspace and the host's prebuilt
set, and SHALL fetch online only when offline resolution fails.

#### Scenario: a start whose lock the prebuilt set covers stays offline {#sandbox/FR-290/S1}
- **GIVEN** a workspace whose `mix.lock` the prebuilt set covers and no route to Hex
- **WHEN** its application starts
- **THEN** the dependency step succeeds and the application answers

#### Scenario: a dependency the set lacks is fetched {#sandbox/FR-290/S2}
- **GIVEN** a workspace locking a package missing from the prebuilt set
- **WHEN** its application starts
- **THEN** the offline step fails, the online fetch runs, and the application answers

### Requirement: `sandbox/FR-287` — the platform records how much memory each sandbox uses

On every gateway sample (`deployment/FR-035`) the platform SHALL record, for
each running BEAM sandbox, the peak memory its scope used since the last
reading, against its environment, and SHALL keep 15 days of readings. A
sandbox that cannot be read SHALL be skipped and logged without failing the
sample.

#### Scenario: a running sandbox's peak is recorded {#sandbox/FR-287/S1}
- **GIVEN** a running sandbox whose scope reports a peak of 220 MB
- **WHEN** the gateway sample runs
- **THEN** a reading of 220 MB is recorded against the sandbox's environment

#### Scenario: an unreadable sandbox does not stop the sample {#sandbox/FR-287/S2}
- **GIVEN** two running sandboxes, one whose scope cannot be read
- **WHEN** the gateway sample runs
- **THEN** the other sandbox's reading is recorded and the failure is logged

### Requirement: `sandbox/FR-288` — a placement reserves what its sandbox uses, between a floor and its cap

The memory a placement reserves under `sandbox/FR-279` SHALL be the 95th
percentile of the environment's readings over the last seven days with
configured headroom, no less than a configured floor and no more than the
sandbox's cap. An environment with no readings SHALL reserve the floor plus
a configured cold-start allowance. When a running sandbox's latest reading
exceeds its reservation, the platform SHALL raise the reservation to fit and
SHALL NOT stop the sandbox; while a gateway's reservations exceed its total
it SHALL place no new sandbox there. A gateway's total SHALL be its sandbox
slice's memory limit as read on registration and on every sample. The cap
SHALL remain the limit the kernel enforces on the sandbox. A browser run
(`sandbox/FR-283`) has no environment and SHALL keep reserving its cap.

#### Scenario: a measured sandbox reserves its use {#sandbox/FR-288/S1}
- **GIVEN** a floor of 256 MB, headroom of 25 % and an environment whose readings have a 95th percentile of 240 MB
- **WHEN** its sandbox is placed
- **THEN** the placement reserves 300 MB

#### Scenario: a new environment reserves the floor and the allowance {#sandbox/FR-288/S2}
- **GIVEN** a floor of 256 MB, a cold-start allowance of 512 MB and an environment with no readings
- **WHEN** its sandbox is placed
- **THEN** the placement reserves 768 MB

#### Scenario: a sandbox that grows is re-reserved, not stopped {#sandbox/FR-288/S3}
- **GIVEN** a running sandbox reserving 300 MB whose latest reading is 450 MB
- **WHEN** the sample is recorded
- **THEN** the placement reserves at least 450 MB and the sandbox is still running

#### Scenario: a gateway's total follows its slice {#sandbox/FR-288/S4}
- **GIVEN** a gateway registered with a total of 2481 MB whose slice limit is raised to 5200 MB
- **WHEN** the next sample runs
- **THEN** the gateway's total is 5200 MB

### Requirement: `sandbox/FR-293` — a sandbox stopped for idleness is not announced

A stop made by the idle sweep (`sandbox/FR-274`) SHALL NOT send the
environment-stopped notification; every other stop SHALL send it as before.

#### Scenario: an idle stop sends no mail {#sandbox/FR-293/S1}
- **GIVEN** a person subscribed to an environment's stop notifications
- **WHEN** the idle sweep stops its sandbox
- **THEN** no notification is sent

#### Scenario: a deliberate stop still sends one {#sandbox/FR-293/S2}
- **GIVEN** the same subscription
- **WHEN** a builder stops the environment
- **THEN** one notification is sent

### Requirement: `sandbox/FR-295` — a starting release adopts what its gateway runs

When a platform release connects to a gateway, every sandbox the gateway
reports running and a record claims SHALL be adopted without a restart.
A sandbox that no record claims, or whose record reads stopped, SHALL be
stopped. A record that reads running and has no sandbox on its gateway
SHALL be relaunched.

#### Scenario: a claimed sandbox is adopted {#sandbox/FR-295/S1}
- **GIVEN** a gateway running a sandbox whose record reads running
- **WHEN** a platform release connects
- **THEN** the record still reads running and the gateway reports no stop or start for it

#### Scenario: an orphan is stopped {#sandbox/FR-295/S2}
- **GIVEN** a gateway running a sandbox that no record claims
- **WHEN** a platform release connects
- **THEN** the gateway stops that sandbox and the platform logs its id

#### Scenario: a lost sandbox is relaunched {#sandbox/FR-295/S3}
- **GIVEN** a record reading running whose sandbox the gateway does not report
- **WHEN** a platform release connects
- **THEN** the sandbox is started again and the record reads running

### Requirement: `sandbox/FR-296` — an owed start outlasts a host fault

A start owed to a sandbox that was running SHALL be retried with backoff
for at least 30 minutes while it fails for a host cause. Meanwhile the
person SHALL see the starting page, not the fault page. A record left
`failed` by a host-cause start failure SHALL be relaunched once a start on
its host succeeds again. A start that fails for a tenant cause SHALL fail
once, as before.

#### Scenario: a host that recovers relaunches every owed sandbox {#sandbox/FR-296/S1}
- **GIVEN** three sandboxes owed a start and a host whose launches fail for five minutes
- **WHEN** launches succeed again
- **THEN** all three run, none read `failed`, and every request in between answered the starting page

#### Scenario: a tenant-cause failure is not retried {#sandbox/FR-296/S2}
- **GIVEN** a sandbox owed a start whose tenant code is killed out of memory at boot
- **WHEN** the start fails
- **THEN** the record reads `failed`, the fault page is served, and no further start is queued

#### Scenario: a host-cause failure left earlier is repaired {#sandbox/FR-296/S3}
- **GIVEN** a record reading `failed` after a host-cause start failure, and its host launching again
- **WHEN** another sandbox on that host starts successfully, or a request arrives for the failed one
- **THEN** a start is queued for the failed record and the person sees the starting page

### Requirement: `sandbox/FR-299` — a sandbox's soft limit follows its use

A sandbox SHALL start with a soft memory limit of twice its environment's
95th percentile memory of the last seven days, at least 256 MB, and at most
the host's soft-limit ratio of its cap. An environment with no readings
SHALL keep the ratio's limit.

#### Scenario: a measured environment gets twice its use {#sandbox/FR-299/S1}
- **GIVEN** an environment whose readings have a 95th percentile of 240 MB, a cap of 1536 MB and a ratio of 0.85
- **WHEN** its sandbox starts
- **THEN** the sandbox's soft limit is 480 MB

#### Scenario: the soft limit never passes the ratio's {#sandbox/FR-299/S2}
- **GIVEN** an environment whose readings have a 95th percentile of 1000 MB, a cap of 1536 MB and a ratio of 0.85
- **WHEN** its sandbox starts
- **THEN** the sandbox's soft limit is 1305 MB

#### Scenario: a new environment keeps the ratio {#sandbox/FR-299/S3}
- **GIVEN** an environment with no readings
- **WHEN** its sandbox starts
- **THEN** the sandbox carries no soft limit of its own

### Requirement: `sandbox/FR-300` — a start waits while sandboxes stall on memory

When some task in the local sandbox slice stalled on memory for more than
the pressure limit of the last ten seconds, the local gateway SHALL take no
new sandbox. The start SHALL go to another gateway with room, or wait in the
capacity queue. Pressure that cannot be read SHALL not hold a start back.

#### Scenario: a pressured host makes the start wait {#sandbox/FR-300/S1}
- **GIVEN** a local gateway with room whose slice reads `some avg10=25.00`, and a limit of 10
- **WHEN** a sandbox starts
- **THEN** the start answers waiting and no placement is made

#### Scenario: a calm host takes the start {#sandbox/FR-300/S2}
- **GIVEN** a local gateway with room whose slice reads `some avg10=2.00`, and a limit of 10
- **WHEN** a sandbox starts
- **THEN** the sandbox runs, placed on that gateway

#### Scenario: unreadable pressure does not hold a start {#sandbox/FR-300/S3}
- **GIVEN** a local gateway with room whose slice has no `memory.pressure`
- **WHEN** a sandbox starts
- **THEN** the sandbox runs

### Requirement: `sandbox/FR-301` — opening a project starts its stopped preview

When the studio starts watching a development environment whose on-demand
sandbox reads stopped, a start SHALL be queued for it. A sandbox in any
other state, or a production environment, SHALL get no start from it.

#### Scenario: a stopped preview is warmed {#sandbox/FR-301/S1}
- **GIVEN** a development environment whose sandbox reads stopped
- **WHEN** the studio starts watching it
- **THEN** one cold start is queued for the environment

#### Scenario: anything else is left as it is {#sandbox/FR-301/S2}
- **GIVEN** a development environment whose sandbox reads running, and a production environment whose sandbox reads stopped
- **WHEN** the studio starts watching each
- **THEN** no cold start is queued

### Requirement: `sandbox/FR-279` — every sandbox is placed on a gateway with room for its cap

Starting a BEAM sandbox SHALL reserve its memory cap on an `:available`
gateway whose reserved memory plus the cap fits its total, and SHALL record
one active placement. Stopping or losing the sandbox SHALL release the
reservation. When no gateway has room, the start SHALL wait for capacity:
the person SHALL see their preview as waiting, and the sandbox SHALL start
as soon as a reservation fits. A wait SHALL never surface as a failure.

#### Scenario: a sandbox lands where there is room {#sandbox/FR-279/S1}
- **GIVEN** two available gateways, the first without room for a sandbox's cap and the second with room
- **WHEN** the sandbox is started
- **THEN** it runs on the second gateway, whose reserved memory grew by the cap, and the first is unchanged

#### Scenario: no room waits and then starts {#sandbox/FR-279/S2}
- **GIVEN** every gateway full
- **WHEN** a sandbox is started, and then another sandbox stops
- **THEN** the preview shows waiting for capacity until the stop, and then the sandbox runs

### Requirement: `sandbox/FR-280` — a gateway on another host is admitted only after its own conformance run

A gateway SHALL be admitted only after ex_sandbox's conformance suite has
passed on that gateway's host, launched through the same remote path its
sandboxes use. A failed group SHALL keep the gateway out of placement and
name the group. A sandbox on any gateway SHALL be confined the same as on
the first: the same isolation tests SHALL pass against a sandbox placed on
each gateway.

#### Scenario: a host that cannot confine is not admitted {#sandbox/FR-280/S1}
- **GIVEN** a registered gateway whose host refuses unprivileged user namespaces
- **WHEN** it is admitted
- **THEN** admission fails naming the failed conformance group, and no sandbox is placed on it

#### Scenario: a remote sandbox is as confined as a local one {#sandbox/FR-280/S2}
- **WHEN** the isolation suite runs against a sandbox placed on the second gateway
- **THEN** every case that passes on the first gateway passes on the second

### Requirement: `sandbox/FR-281` — losing a gateway restarts its sandboxes on another

When a gateway is marked unavailable, its active placements SHALL be
released and each running sandbox SHALL be started again on a gateway with
room, under `sandbox/FR-279`. A person viewing such a sandbox SHALL see the
preview reconnect without action on their part.

#### Scenario: a gateway goes away mid-session {#sandbox/FR-281/S1}
- **GIVEN** a running sandbox on the second gateway and room on the first
- **WHEN** the second gateway is marked unavailable
- **THEN** the sandbox's placement on it is released and the sandbox runs on the first gateway

### Requirement: `sandbox/FR-104` — a failed deployment restores the previous artifact, unwinds only what it applied, and says which phase failed

A deployment that fails SHALL re-pin the artifact the environment pinned before
it, and SHALL re-apply that artifact to the environment.

A deployment that applied migrations SHALL unwind **exactly the migration
versions it applied** and no others.

Evidence: [2026-09-14-publish-to-a-named-environment](../../changes/archive/2026-09-14-publish-to-a-named-environment/specs/sandbox/spec.md).

A failed deployment SHALL record which phase failed and SHALL retain the output
captured from that phase.

A deployment whose rollback also failed SHALL be distinguishable from one that
failed and rolled back cleanly.

#### Scenario: a failed deployment restores the previously pinned artifact {#sandbox/FR-104/S1}

- **WHEN** a deployment fails after the environment had a pinned artifact
- **THEN** the environment's pinned artifact is the one it pinned before the deployment
- **AND** that artifact is the one applied to the environment

#### Scenario: a rollback unwinds only this deployment's migrations {#sandbox/FR-104/S2}

- **WHEN** a deployment that applied migrations fails, against a store that already carried migrations from earlier deployments
- **THEN** the migrations this deployment applied are unwound
- **AND** the migrations that were already applied before it remain applied

#### Scenario: a failure names its phase and keeps its output {#sandbox/FR-104/S3}

- **WHEN** a deployment fails
- **THEN** the record names which phase failed
- **AND** the output captured from that phase is readable from the record afterwards, with no listener having been subscribed

#### Scenario: a failed rollback is not a clean one {#sandbox/FR-104/S4}

- **WHEN** a deployment fails and its rollback also fails
- **THEN** the record is distinguishable from a deployment that failed and rolled back cleanly

### Requirement: `sandbox/FR-108` — a secret reaches the application through its own environment, cannot displace a value the platform issued, and takes effect when the application next starts

A stored secret SHALL reach the project's application as a value in the
environment of the process that runs it, under the name it was stored as. The
platform already has this mechanism and SHALL use it rather than a second one:
the environment is delivered as a file in the environment's own workspace, which
is the sandbox's own bind mount, written so that only its owner may read it, and
sourced by the command that starts the application.
`Axonn.Hosting.Credentials` established the mechanism for the database
credential and its reasoning carries over whole — including that a second
provisioning path is a second place the guarantee can be wrong.

**A stored secret SHALL NOT be able to displace a value the platform issues**,
and the platform SHALL hold two independent protections against it rather than
one. The name check `sandbox/FR-107` requires is the first. The second is the
order in which the environment is assembled: the stored secrets SHALL be applied
before the platform's own values, so that a name which reached storage despite
the check still loses. Neither protection MUST be removed on the grounds that
the other exists; that is the argument `Lagrange.ModelAccess.Credential` makes about
its own pair, in a different register.

A secret SHALL NOT be passed on a command line and SHALL NOT be written to a
log. A process's arguments are readable by every process on the host.

**The stored rows are the truth and the file is derived from them.** The file
SHALL be written when an environment's workspace is prepared and rewritten when
a row changes. A rewrite that cannot be performed SHALL NOT fail the write: the
secret is stored, and the next rewrite delivers it.

**A changed secret reaches the application when the application next starts, and
the platform SHALL NOT pretend otherwise.** A running server read its
environment once, at boot, and a generated configuration reads with a fetch that
raises when a value is absent. Nothing in this requirement restarts anything,
reloads anything, or reaches into a running process's environment. What it
obliges instead is disclosure: a surface offering the control MUST name what
makes its effect observable (`studio/FR-198`).

An application started without an environment it needs raises at boot, in a
container that is running, reachable and answering nothing — which is the
failure mode `MaterializedApp` records for the database credential. A secret
that is stored but not yet delivered therefore SHALL NOT be reported as
delivered.

#### Scenario: the value is in the environment the application reads {#sandbox/FR-108/S1}
- **WHEN** a secret is stored for a project and that project's environment's
  workspace is prepared
- **THEN** the workspace's application environment file carries the value under
  the stored name
- **AND** the command that starts the application sources that file before
  starting the server

#### Scenario: it cannot take a name the platform issued {#sandbox/FR-108/S2}
- **WHEN** the application's environment is assembled for an environment whose
  project holds a secret, including one holding a name the platform issues
- **THEN** the file is readable only by its owner and sits inside that
  environment's own workspace
- **AND** every value the platform issues has the value the platform issued

#### Scenario: a delivery that could not happen {#sandbox/FR-108/S3}
- **WHEN** a secret is set and the file cannot be rewritten
- **THEN** the write succeeds and the secret is stored
- **AND** a later rewrite delivers it, and nothing reported it as delivered in
  between

### Requirement: `sandbox/FR-238` — a deployment moves only along its declared phases, and a move the platform refuses ends the deployment rather than stranding it

A deployment SHALL move only along its declared phase order. Each working
phase is followed by the next: `admitted`, `building`, `migrating`,
`applying`, `smoking`. Only `smoking` may become `live`. Any working phase
after `admitted` may become `rolling_back`. `rolling_back` may become
`rolled_back`. Any in-flight state may become `failed`. Every other move
SHALL be refused.

When a move is refused, the deployment SHALL NOT stay in the state it held.
If the refused move was into a working phase, it SHALL be answered as that
phase failing: the deployment rolls back, the environment's pin returns to the
artifact it served before, and the recorded failure output names the move that
was refused. If the refused move was into `rolling_back` or a terminal state,
the deployment SHALL end `failed` with a failure output that names that move.

A deployment the platform finds orphaned at boot SHALL be ended in one step.
Its pin is restored, its failure is attached and its state is ended together,
or none of these happen and the next boot tries again.

Evidence: [2026-09-26-declare-the-deployment-phase-order](../../changes/archive/2026-09-26-declare-the-deployment-phase-order/specs/sandbox/spec.md).

#### Scenario: a move out of order is refused {#sandbox/FR-238/S1}

- **WHEN** a deployment in `smoking` is asked to advance to `building`
- **THEN** the move is refused and the deployment's state is unchanged by that call

#### Scenario: a refused phase move rolls the deployment back and names the move {#sandbox/FR-238/S2}

- **WHEN** the worker's move into a working phase is refused
- **THEN** the deployment ends `rolled_back` (or `failed` if the rollback itself fails), the environment's pin is the artifact it served before, and the failure output names the refused move

#### Scenario: an orphan ending is all or nothing {#sandbox/FR-238/S3}

- **WHEN** the boot sweep ends an orphaned deployment and restoring the environment's pin fails
- **THEN** the deployment is still in the state it held, with no failure attached, and a later sweep can end it

#### Scenario: the worker's walk is inside the declared graph {#sandbox/FR-238/S4}

- **WHEN** a deployment succeeds through every phase
- **THEN** each move it made was an allowed move, and it ends `live` with `started_at` and `finished_at` set

### Requirement: `sandbox/FR-239` — a publish finishes when the router is slow, failing or absent

A publish that has passed its smoke check SHALL reach its live state whatever
the router does with the route change it asks for. The router may answer, answer
with an error, not be running, or not answer at all. The publish SHALL NOT wait
for the router longer than a fixed bound of a few seconds, and it SHALL NOT fail,
crash or stay in flight because of the router.

The pin and the environment's serving address move as they do today
(`routing/FR-033`). A route change the publish could not confirm SHALL be logged
with the deployment and the reason, and the next reconcile pass carries it.

On a sandbox that serves from slots, the previous instance SHALL be stopped only
once the router has confirmed the route moved, or when no router runs on this
host. When the move is unconfirmed, the previous instance keeps running, so a
hostname whose route still names it is answered rather than dropped. The next
publish into that slot stops it before starting its own candidate.

Evidence: [2026-09-26-finish-a-publish-when-the-router-is-slow](../../changes/archive/2026-09-26-finish-a-publish-when-the-router-is-slow/specs/sandbox/spec.md).

#### Scenario: a router that never answers does not hold the cutover {#sandbox/FR-239/S1}

- **WHEN** a publish's smoke check passes and the router accepts the route request but never answers
- **THEN** the cutover completes within the bound
- **AND** the environment is pinned to the new artifact and its serving address is the candidate's
- **AND** a log line records that the route move was not confirmed

#### Scenario: an unconfirmed route move keeps the previous instance serving {#sandbox/FR-239/S2}

- **WHEN** a slotted publish's cutover asks the router to move the route, and the router does not answer or answers with an error
- **THEN** the cutover completes and the candidate's slot is the serving slot
- **AND** the previous instance is not stopped

#### Scenario: no router on this host changes nothing {#sandbox/FR-239/S3}

- **WHEN** a slotted publish's cutover runs on a host where no router is running
- **THEN** the cutover completes and the previous instance is stopped

### Requirement: `sandbox/FR-114` — a publish never interrupts the version that is serving, and traffic moves only after the new version passes its smoke check

While a deployment is in flight, the version the environment served before it
SHALL keep answering every request, unchanged. The new version SHALL be built
in a directory of its own. A build SHALL NOT write into the directory the
serving instance runs from.

The new version SHALL be started as a **candidate** instance beside the
serving one, on an address of its own, and the smoke check
(`sandbox/FR-104/S3`'s `smoke` phase) SHALL be asked of the candidate's
address. The environment's serving address SHALL move to the candidate in one
step, and only after the candidate has passed the smoke check and the pin has
advanced. The previous instance SHALL be stopped only after that move.

A deployment that fails at any phase before the move SHALL leave the previous
instance running and serving, and SHALL stop the candidate. Nothing about the
previous instance is then re-applied, because nothing about it changed.

Evidence: [2026-10-08-publish-without-taking-the-live-version-down](../../changes/archive/2026-10-08-publish-without-taking-the-live-version-down/specs/sandbox/spec.md).

A first publish has no previous instance. Its hostname SHALL answer as
starting until the deployment is live, as it does today.

Each slot, and the directory holding the slots, SHALL stay owned by the
platform across every sandbox start and command. Only a slot's contents,
never its `.git`, SHALL be handed to the sandbox's uid. A slot whose
directory or `.git` the platform does not own SHALL be discarded and made
again, never re-owned. A `.git` the tenant wrote names the gitdir, and so the
programs, that the platform's git would run outside the sandbox. No
directory in the workspace SHALL carry the sticky bit.

#### Scenario: the previous version answers throughout a publish {#sandbox/FR-114/S1}

- **WHEN** an environment serving an artifact is published to, and the
  deployment is in any phase before live
- **THEN** a request to the environment's hostname is answered by the
  previously pinned artifact
- **AND** the directory that artifact's instance runs from is unchanged

#### Scenario: a candidate that fails its smoke check never receives traffic {#sandbox/FR-114/S2}

- **WHEN** a deployment's candidate instance fails the smoke check
- **THEN** the environment's serving address is still the previous instance's
- **AND** the previous instance was never stopped
- **AND** the candidate is stopped and the deployment ends rolled back

#### Scenario: traffic moves only after the smoke check, then the previous instance stops {#sandbox/FR-114/S3}

- **WHEN** a deployment's candidate passes the smoke check
- **THEN** the pin advances, and then the serving address becomes the
  candidate's
- **AND** the previous instance is stopped only after the serving address
  moved

#### Scenario: a first publish answers as starting until live {#sandbox/FR-114/S4}

- **WHEN** an environment with no pinned artifact is published to, and the
  deployment is not yet live
- **THEN** its hostname answers as starting, and no request reaches the
  candidate

#### Scenario: a slot the tenant was given is made again, not trusted {#sandbox/FR-114/S5}

- **WHEN** a publish's free slot, or that slot's `.git`, is owned by the
  sandbox's uid
- **THEN** the slot is removed and recreated as a worktree of the root, and
  the publish continues
- **AND** after the next sandbox start, `.slots`, each slot and each slot's
  `.git` are owned by the platform, and the slots' other contents by the
  sandbox's uid

### Requirement: `sandbox/FR-115` — every deployment ends, and a platform restart does not stop a published application

A deployment SHALL reach a terminal state (`live`, `rolled_back` or `failed`)
whatever happens inside it. A phase that raises or exits SHALL fail as that
phase, with the exception as its output, and SHALL roll back like any other
failure.

A deployment left in an in-flight state by a platform restart SHALL be ended
when the platform boots. It is failed under the phase its state names, with
output saying the platform restarted, and then rolled back. The previous
instance is still serving (`sandbox/FR-114`), so ending the deployment only
has to stop the candidate, unwind this deployment's migrations and restore
the pin.

A platform restart SHALL NOT stop a published application. A sandbox and the
instances it runs SHALL outlive the platform process that started them.

Evidence: [2026-10-08-publish-without-taking-the-live-version-down](../../changes/archive/2026-10-08-publish-without-taking-the-live-version-down/specs/sandbox/spec.md).

#### Scenario: a phase that raises fails as that phase {#sandbox/FR-115/S1}

- **WHEN** a deployment's phase raises an exception
- **THEN** the deployment records that phase as the failed one, with the
  exception in its output
- **AND** the deployment ends rolled back or failed, not in the state it
  raised in

#### Scenario: a deployment interrupted by a platform restart is ended at boot {#sandbox/FR-115/S2}

- **WHEN** the platform boots and a deployment is in an in-flight state with
  no job running it
- **THEN** the deployment is ended rolled back or failed
- **AND** its failure output says the platform restarted during it

#### Scenario: a platform restart leaves published applications serving {#sandbox/FR-115/S3}

- **WHEN** the platform process restarts while an environment is live
- **THEN** the environment's hostname keeps answering from its pinned
  artifact throughout

### Requirement: `sandbox/FR-241` — an application declares what it needs in one file, and the platform makes the project match it

Every materialized application MUST carry a declaration file at its root naming
the secrets, settings, network hosts and next steps it needs. After every
materialization, every install and every coder turn, the platform MUST
reconcile the project with it:

- each declared secret is declared on the project with its purpose and its
  default (`sandbox/FR-107`); a stored value is never touched by this;
- each declared setting exists with its default, and a value already set is
  kept;
- each declared host is granted with source `build`, and every `build` grant
  for a host the file no longer names is revoked. A grant a person or an agent
  made through another path is not revoked by this;
- each next step not yet offered is offered once.

A file that does not parse, or an entry that is malformed, MUST NOT fail the
turn or the build. The well-formed entries are reconciled, and each malformed
one goes into the next coder turn's brief naming the line and what is wrong.

Reconciliation MUST be idempotent: run twice on one file, the second run changes
nothing.

#### Scenario: a second feature does not cut the first one's network {#sandbox/FR-241/S1}

- **WHEN** an application's file names `api.stripe.com`, and an install adds
  `api.postmarkapp.com` to it
- **THEN** both hosts are granted to the project

#### Scenario: a host the file drops is revoked, a person's grant is not {#sandbox/FR-241/S2}

- **WHEN** a host is removed from the file, and the person had separately granted
  another host
- **THEN** the removed host's build grant is revoked
- **AND** the person's grant remains

#### Scenario: a malformed entry goes to the coder, the rest applies {#sandbox/FR-241/S3}

- **WHEN** a coder turn leaves the file with one well-formed setting and one host
  entry with no port
- **THEN** the setting exists on the project
- **AND** the next coder turn's brief names the host entry and the missing port
- **AND** the turn is not failed for it

#### Scenario: reconciliation is idempotent {#sandbox/FR-241/S4}

- **WHEN** the same file is reconciled twice
- **THEN** the second reconciliation writes no row and revokes no grant

### Requirement: `sandbox/FR-242` — a setting is a project's non-secret value, readable and changeable by its agents, and every change says who made it

A project MUST be able to hold settings: a name and a value its application
reads at runtime, delivered through the same environment file as its secrets
(`sandbox/FR-108`), under the same name rules (`sandbox/FR-107`). Unlike a
secret, a setting's value MUST be readable by the person, by the project's
agents and by the studio.

A project's agents MAY change a setting's value. Every change MUST record the
previous value, the new value, and who made it (a person or the run and role),
and a change an agent made MUST appear in that run's transcript.

A name MUST NOT be both a setting and a secret of one project.

#### Scenario: an agent changes the currency {#sandbox/FR-242/S1}

- **WHEN** a Coder in a run sets the setting `CURRENCY` from `usd` to `eur`
- **THEN** the application receives `eur` at its next start
- **AND** the setting's history records `usd`, `eur` and the run and role
- **AND** the run's transcript shows the change

#### Scenario: a setting cannot shadow a secret {#sandbox/FR-242/S2}

- **WHEN** a setting is declared under a name the project holds as a secret
- **THEN** the setting is not created
- **AND** the refusal names the existing secret

### Requirement: `sandbox/FR-243` — a project records each catalog item installed in it

Each install of a catalog item into a project's application MUST record the item,
its version, and when and by whom it was installed. Installing an item that is
already recorded MUST update its version and MUST NOT create a second record.
The record is what the studio shows as connected and what the Planner is told is
installed.

#### Scenario: an install is recorded once {#sandbox/FR-243/S1}

- **WHEN** `contact` is installed twice into one project
- **THEN** one record names `contact` with the later version

### Requirement: `sandbox/FR-244` — a project connected to Stripe records the account, and its key is the project's secret

A project MUST be able to hold one payment connection: the Stripe account it is
connected to, whether that account is live, how it was connected (signed in, or
a pasted key), and the webhook endpoint registered for it. Connecting through
sign-in MUST store the account's key as the project's `STRIPE_SECRET_KEY`
(`sandbox/FR-107`), and the key MUST NOT be stored anywhere else. Disconnecting
MUST remove the connection, the key the connection stored, and the webhook
endpoint, and the application falls back to the platform's test default.

A connection is the owner's: a person or agent of another owner MUST NOT read
or change it.

#### Scenario: signing in sets the key without the person seeing it {#sandbox/FR-244/S1}

- **WHEN** a person completes the Stripe sign-in for a project
- **THEN** the project's `STRIPE_SECRET_KEY` is set
- **AND** the connection records the account id and whether it is live

#### Scenario: disconnecting returns the store to test mode {#sandbox/FR-244/S2}

- **WHEN** the person disconnects Stripe
- **THEN** the project's key is unset, the endpoint is removed at Stripe
- **AND** the application's checkout says no real payment is taken

### Requirement: `sandbox/FR-245` — the platform registers the application's webhook with Stripe and keeps it on the application's address

When a project whose application declares `STRIPE_WEBHOOK_SECRET` has a Stripe
key and a published production address, the platform MUST register one webhook
endpoint at that address for the events the payments integration handles, and
MUST store the endpoint's signing secret as the project's
`STRIPE_WEBHOOK_SECRET`. When the address changes the endpoint MUST move to it; when the key changes to another
account the old endpoint MUST be removed and a new one registered. Other
environments confirm orders through the return page only (`design/FR-322`).

Registration MUST NOT block a build, a publish or a key change. A registration
Stripe refuses or that cannot reach Stripe MUST be retried, and while it has
not succeeded the project's settings MUST say the webhook is not registered and
why. The return page keeps confirming orders meanwhile (`design/FR-322`).

#### Scenario: publishing registers the endpoint {#sandbox/FR-245/S1}

- **WHEN** a connected store is published to production at its address
- **THEN** Stripe has one endpoint at that address's webhook path
- **AND** the project's `STRIPE_WEBHOOK_SECRET` is its signing secret

#### Scenario: a domain change moves the endpoint, not duplicates it {#sandbox/FR-245/S2}

- **WHEN** the store's production address changes
- **THEN** Stripe has one endpoint, at the new address

#### Scenario: Stripe being down does not fail the publish {#sandbox/FR-245/S3}

- **WHEN** Stripe cannot be reached while a store is published
- **THEN** the publish succeeds
- **AND** settings say the webhook is not registered yet, and a retry is scheduled

### Requirement: `sandbox/FR-246` — a host an application declares is granted as the build's

Reconciling an application's declaration (`sandbox/FR-241`) MUST grant each
declared host and port with source `build`, unless the platform refuses that
host for every environment (`sandbox/FR-234`). A refused host MUST NOT be
granted and MUST be logged with the file that declared it. A host the
declaration no longer names MUST lose its `build` grant.

The reconcile MUST NOT fail over it: every other entry of the declaration is
applied.

#### Scenario: a declared host is granted as the build's {#sandbox/FR-246/S1}

- **WHEN** an application's `axonn.yaml` declares `api.example-crm.io:443`, and the project is reconciled
- **THEN** the project holds a `build` grant for `api.example-crm.io:443`
- **AND** every secret and setting the file declares is applied

#### Scenario: a catalog item's host is granted {#sandbox/FR-246/S2}

- **WHEN** `payments` is installed and its declaration names `api.stripe.com:443`
- **THEN** the sandbox can reach `api.stripe.com:443`

### Requirement: `sandbox/FR-247` — a sandbox database is created with the platform's extension set

Creating a sandbox database MUST also create, in that database, the extensions
`vector`, `pg_trgm`, `citext`, `btree_gist`, `unaccent` and `ltree`, as the privileged
role, before the sandbox's role first connects. Provisioning an existing
database MUST create any of them it lacks and change nothing else.

An extension the server cannot create MUST NOT fail provisioning: the database
MUST be created with the others, the missing extension MUST be recorded on the
sandbox, and the Coder's next brief MUST name it. The sandbox's role MUST NOT
gain any privilege it did not have.

#### Scenario: a new database has the set {#sandbox/FR-247/S1}

- **WHEN** a sandbox is provisioned
- **THEN** its database has all six extensions
- **AND** the sandbox's role can create a table with a `vector(3)` column and
  an HNSW index on it, and cannot create an extension itself

#### Scenario: a server without pgvector still provisions {#sandbox/FR-247/S2}

- **WHEN** a sandbox is provisioned on a server that has no `vector` extension
- **THEN** the database is created with the other five
- **AND** the sandbox records `vector` as missing, and the Coder's brief says
  so

### Requirement: `sandbox/FR-249` — a migrate that fails part-way is unwound to what the store held before it

A deployment whose migrate phase fails after it read the store's history SHALL unwind the migration versions that the phase applied before it failed, and no others, exactly as a deployment that fails in a later phase does (`sandbox/FR-104`). The failure SHALL carry what the rollback needs; it SHALL NOT depend on the phase having succeeded.

A deployment whose migrate failed before it applied anything, or whose failure came from an earlier phase, SHALL run no rollback and SHALL leave the migrations that earlier deployments applied standing.

A rollback that cannot unwind what the migrate applied SHALL end the deployment `:failed` at the `:rollback` phase (`sandbox/FR-104/S4`), never `:rolled_back`.

#### Scenario: the migrations applied before the failing one are unwound {#sandbox/FR-249/S1}

- **WHEN** a deployment's migrate applies a migration and then fails on the next, against a store that already carried a migration from an earlier deployment
- **THEN** the store holds the migrations it held before the deployment and nothing else
- **AND** the deployment is `:rolled_back` and names the `:migrate` phase and its output

#### Scenario: a failure that applied nothing runs no rollback {#sandbox/FR-249/S2}

- **WHEN** a deployment's first migration fails, or a phase before the migrate fails
- **THEN** no rollback command is run and the earlier deployment's migrations stand
- **AND** the deployment is `:rolled_back` and names the phase that failed

#### Scenario: a rollback that cannot undo them is not a clean one {#sandbox/FR-249/S3}

- **WHEN** a deployment's migrate applies a migration and then fails, and the rollback fails
- **THEN** the deployment is `:failed` and names the `:rollback` phase with its output
- **AND** the migration the deployment applied is still in the store for a person to see

### Requirement: `sandbox/FR-248` — a publish ships proven code, proving first when the source moved

Every proof that passes on an environment's workspace SHALL record the
commit and tree it proved on that environment, whether it was a coder's
check, a stage's proof or a publish's.

A publish SHALL compare the source workspace's tree, after checkpointing
uncommitted edits, with the source environment's proven tree:

- The same tree SHALL publish as before.
- A different tree, or none proven, SHALL be proven before the build. A
  passing proof SHALL record it and publish it. A failing proof, or one that
  cannot run, SHALL end the deployment before anything is built or migrated,
  with the failed step and its output, and the published version SHALL stay
  as it was.
- The person SHALL be offered, beside that failure, to publish the last
  proven version, which publishes that commit rather than the workspace's
  head. That offer is absent when nothing was ever proven.

The proof SHALL NOT be skipped for the person's own edits: what the person
sees in the published application is what passed.

#### Scenario: a proven head publishes without a second proof {#sandbox/FR-248/S1}

- **WHEN** a run's proof passed and the person presses Publish without
  further edits
- **THEN** the deployment runs no proof and reaches `live`

#### Scenario: an unproven head is proven first {#sandbox/FR-248/S2}

- **WHEN** the person edited a page after the last proof and presses Publish
- **THEN** the deployment proves the workspace before building
- **AND** on a pass it records the new proven tree and reaches `live`

#### Scenario: a failing head is not shipped {#sandbox/FR-248/S3}

- **WHEN** the workspace's head fails the proof at `compile`
- **THEN** the deployment ends failed at its proof phase with the compile
  output
- **AND** the environment's pinned artifact is unchanged
- **AND** the person can publish the last proven version

#### Scenario: publishing the last proven version {#sandbox/FR-248/S4}

- **WHEN** the person chooses to publish the last proven version
- **THEN** the deployment builds that commit, not the workspace's head, and
  reaches `live`

### Requirement: `sandbox/FR-255` — the application's sandbox image carries only what the application needs

The image an application's sandbox runs from SHALL carry what the generated
application needs to compile, test and serve: its language runtime, its build
tools and its pre-fetched dependencies. Tools the platform offers its roles --
a browser for screenshots, or any other development or test tool the
application does not itself run -- SHALL be platform services reached from
outside the sandbox, and SHALL NOT be installed in the image.

The image SHALL be built on the slim variant of its pinned language base, and
SHALL NOT store a second copy of any layer's files to change their owner.

Evidence: [2026-10-21-sandbox-carries-only-the-application](../../changes/archive/2026-10-21-sandbox-carries-only-the-application/specs/sandbox/spec.md).

#### Scenario: the image recipe names a slim base and no browser {#sandbox/FR-255/S1}

- **WHEN** the recipe the platform builds the application's sandbox image from
  is read
- **THEN** its base is the slim variant of the pinned language image
- **AND** it installs no browser and no browser fonts, and rewrites no tree's
  ownership in a layer of its own
- **AND** its package and dependency downloads use build caches that are not
  stored in the image

### Requirement: `sandbox/FR-256` — a superseded platform image is removed when its successor is built

When the platform builds one of its own content-tagged images -- the
application's sandbox image or the browser image -- it SHALL then remove every
other tag of that image's repository. A tag a container still uses SHALL be
left in place, and failing to remove it SHALL NOT fail the build. Images the
platform did not build SHALL NOT be touched.

#### Scenario: building an image removes the tags it supersedes {#sandbox/FR-256/S1}

- **WHEN** the platform builds the application's sandbox image or the browser
  image, and older tags of the same repository exist
- **THEN** each older tag is removed and the new tag is kept

#### Scenario: a tag still in use stays {#sandbox/FR-256/S2}

- **WHEN** an older tag is still used by a container
- **THEN** its removal is asked without force, the refusal is tolerated, and the
  build succeeds
