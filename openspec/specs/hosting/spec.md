# hosting Specification

## Purpose
The `Lagrange.Hosting` domain's sandbox, build and publish behaviour.

## Requirements

### Requirement: `agents/FR-490` — fetching dependencies keeps the builds it did not change

A `mix deps.get` the platform runs in a sandbox, at an application's start,
a generation, a publish or a slot's start, SHALL leave every dependency's
build usable when `mix.lock` and every file under `vendor/` are the same
after it as before it and it exited 0. Mix otherwise marks every package
that depends on a path dependency as fetched, on every run, and rebuilds it
from source on the next compile. A changed lock or vendored file SHALL
leave mix's own marks, so the packages they affect rebuild.

#### Scenario: fetching dependencies that changed nothing keeps their builds {#agents/FR-490/S1}

- **WHEN** an application with a vendored path dependency under a Hex
  package starts again with its lock and vendored files unchanged
- **THEN** no dependency is compiled again

#### Scenario: fetching dependencies that changed vendored code rebuilds {#agents/FR-490/S2}

- **WHEN** a file under `vendor/` changed since the last fetch
- **THEN** the packages that depend on it are rebuilt

### Requirement: `agents/FR-491` — the serve step waits for a server that is still compiling

When a route has not answered by the serve step's deadline and the end of
the application's log shows mix still compiling, with no boot line and no
compile error after it, the proof SHALL wait another deadline, up to 600 s
in all, before it reports the route unanswered. A route that answered with
a status is never waited for again.

#### Scenario: a route is asked again while the server is building {#agents/FR-491/S1}

- **WHEN** the deadline passes while the application's log ends in
  `Compiling …`
- **THEN** the route is asked again rather than failing the check

#### Scenario: the wait stops at the build ceiling {#agents/FR-491/S2}

- **WHEN** the log still shows compiling after 600 s
- **THEN** the route is reported unanswered

### Requirement: `sandbox/FR-109` — a Docker-backed stack serves a preview without per-stack configuration

A stack whose registered mechanism launches containers MUST, when the deployment
names no port and no image for it, publish the platform's application port and
run the platform's own fullstack image, named after the files it is built from.
An entry the deployment does name MUST win over the default and over any image
the environment names, including an entry that names no port. With no entry for
its stack, an environment that names an image other than its stack's own name
MUST keep it. A stack backed by the `beam` mechanism MUST, with nothing
configured, publish the same application port and keep its environment's
template name as its image. A stack backed by any other mechanism MUST be
unchanged: no port is published and the image falls back to the environment's
template name.

Where that image is absent on a node that can build it -- a Docker-backed stack is
registered and the image's build recipe is present on disk -- the platform MUST
start building it in the background when the node boots, MUST NOT delay or fail
the boot while doing so, and MUST log the start, the finish and any failure. A
node with no Docker-backed stack, or without the recipe (a release), MUST NOT
attempt a build.

#### Scenario: an unconfigured Docker stack publishes the application port and runs the fullstack image {#sandbox/FR-109/S1}

- **GIVEN** a stack registered to the container mechanism with no port and no image configured
- **WHEN** a sandbox is provisioned for an environment of that stack
- **THEN** its recorded service port is the platform's application port
- **AND** its image is the fullstack image tagged with the digest of its build inputs

#### Scenario: a configured entry wins over the default {#sandbox/FR-109/S2}

- **GIVEN** a Docker-backed stack whose port and image the deployment names explicitly
- **WHEN** a sandbox is provisioned
- **THEN** the named port and image are used, and a port explicitly named as none publishes nothing
- **AND** an environment that names an image of its own gets the named image, not its own

#### Scenario: with no entry, an environment's own image is kept {#sandbox/FR-109/S7}

- **GIVEN** a Docker-backed stack for which the deployment names no image
- **WHEN** a sandbox is provisioned for an environment that names an image other than its stack's name
- **THEN** its image is the one the environment names

#### Scenario: a stack backed by another mechanism is unchanged {#sandbox/FR-109/S3}

- **GIVEN** a stack registered to a mechanism that is neither the container mechanism nor `beam`, with nothing configured
- **WHEN** a sandbox is provisioned
- **THEN** no port is published and the image is the environment's template name

#### Scenario: an unconfigured beam stack publishes the application port and keeps its template name {#sandbox/FR-109/S6}

- **GIVEN** a stack registered to the `beam` mechanism with no port and no image configured
- **WHEN** a sandbox is provisioned for an environment of that stack
- **THEN** its recorded service port is the platform's application port
- **AND** its image is the environment's template name

#### Scenario: an absent image is built at boot without holding the boot {#sandbox/FR-109/S4}

- **GIVEN** a node with a Docker-backed stack, the build recipe on disk, and no image under the expected tag
- **WHEN** the node boots
- **THEN** a build of that tag from the recipe is started in the background
- **AND** a failed build is logged and does not stop the node

#### Scenario: a node that cannot build does not try {#sandbox/FR-109/S5}

- **GIVEN** a node with no Docker-backed stack, or one without the build recipe on disk
- **WHEN** the node boots
- **THEN** no container command is run

### Requirement: `sandbox/FR-111` — a publish builds from the committed dependency lock, and starts from the prebuilt dependencies when the lock matches them

The publish build MUST resolve dependencies from the lock committed at the
published commit, and MUST NOT resolve newer versions than that lock names.
A published artifact is the built application at one commit only if the
commit decides what it was built against.

When the committed lock is identical to the lock the prebuilt dependency set was
resolved from, the build MUST start from the prebuilt, precompiled dependencies
rather than fetching and compiling them.

The prebuilt set MUST be present on every mechanism a publish builds on, not
only in the container image. A host that runs the `beam` mechanism MUST
hold one prebuilt set, compiled by the same toolchain and at the same
workspace path the sandbox builds with, and every sandbox MUST see it
read-only.

A commit with no lock MUST still publish, and MUST start from the prebuilt set
with the prebuilt lock as its own. Nothing in such a commit constrains
resolution, and the prebuilt lock is the one the scaffold's dependencies were
chosen against. The missing lock MUST still be logged against the deployment.

A commit whose lock differs MUST still publish, and MUST start from the
prebuilt set under its own lock: the dependencies whose lock entries differ
are fetched and compiled at the versions its lock names, and every other one
is reused compiled. The difference MUST be logged against the deployment.

#### Scenario: a matching lock skips the dependency fetch {#sandbox/FR-111/S1}

- **WHEN** a commit whose lock matches the prebuilt set is published
- **THEN** the build phase fetches no dependency over the network
- **AND** compiles no dependency the prebuilt set already holds compiled

#### Scenario: the lock decides the versions {#sandbox/FR-111/S2}

- **WHEN** a commit whose lock names a version older than the newest available
  is published
- **THEN** the published application runs the version the lock names

#### Scenario: a commit without a lock still publishes {#sandbox/FR-111/S3}

- **WHEN** a commit with no dependency lock is published
- **THEN** the deployment proceeds past its build phase
- **AND** the build starts from the prebuilt set and its lock
- **AND** the missing lock is logged with the deployment's id

#### Scenario: a lock that differs builds without the prebuilt set {#sandbox/FR-111/S4}

- **WHEN** a commit is published whose lock the check could not compare with
  the prebuilt lock
- **THEN** the build does not copy the prebuilt set
- **AND** the answer is logged with the deployment's id

#### Scenario: a beam sandbox sees the host's prebuilt set {#sandbox/FR-111/S5}

- **WHEN** the platform runs sandboxes on the `beam` mechanism and the host
  names a prebuilt set
- **THEN** every sandbox sees that set read-only
- **AND** the build looks for the prebuilt set where the sandbox sees it

#### Scenario: a lock that differs rebuilds only what differs {#sandbox/FR-111/S6}

- **WHEN** a commit whose lock differs from the prebuilt lock is published
- **THEN** the build starts from the prebuilt set and keeps the commit's lock
- **AND** the difference is logged with the deployment's id

### Requirement: `sandbox/FR-253` — a production build starts from the development build

A production build MUST start from the development workspace's `deps/` and
`_build/dev` of the same project when that workspace's `mix.lock` equals the
deploy's, and from the prebuilt set otherwise. It MUST NOT copy `_build/test`.

#### Scenario: a matching development build seeds the deploy {#sandbox/FR-253/S1}

- **WHEN** the development workspace's lock equals the deploy's
- **THEN** the production build starts from the development workspace's compiled dependencies

#### Scenario: a differing development lock falls back {#sandbox/FR-253/S2}

- **WHEN** the development workspace's lock differs from the deploy's
- **THEN** the production build starts from the prebuilt set

### Requirement: `sandbox/FR-257` — a deployment records when it entered each phase

Every advance of a deployment MUST record the time it entered the new state.
The platform MUST answer the median duration of each phase over its recent live
deployments, and fixed shares when there are too few to take a median.

#### Scenario: an advance is timed {#sandbox/FR-257/S1}

- **WHEN** a deployment advances from proving to building
- **THEN** its record holds the time it entered building

#### Scenario: too few deployments use fixed shares {#sandbox/FR-257/S2}

- **WHEN** fewer than five deployments have gone live
- **THEN** the estimate is the fixed shares

### Requirement: `sandbox/FR-302` — a start refused for a host capability is the host's failure

A start or provision that the sandbox library refuses because the host lacks a capability the mechanism needs, or because no gateway has room, SHALL be recorded under a host cause, with the refusal's own words as its detail. Only a tenant over its own limit SHALL be recorded as the tenant's cap. A record an earlier release filed under the tenant's cap for a refused host capability SHALL be refiled under a host cause at the next boot, keeping its detail.

#### Scenario: a host capability that returns brings the sandbox back {#sandbox/FR-302/S1}

- **GIVEN** one sandbox whose start was refused because a host capability was unavailable, and one that failed over its own memory cap
- **WHEN** the capability is available again and the next repair pass runs
- **THEN** the pass starts the first sandbox again
- **AND** it does not start the second

#### Scenario: a refusal an earlier release misfiled is refiled at boot {#sandbox/FR-302/S2}

- **GIVEN** a `failed` record whose detail is a refused host capability and whose cause reads the tenant's cap
- **WHEN** the platform boots
- **THEN** the record reads a host cause with the same detail, and the repair passes start it again
- **AND** a record over its own cap still reads the tenant's cap

### Requirement: `sandbox/FR-303` — a dependency whose lock entry moved is rebuilt at the application's start

When a workspace's lock names a different version of a dependency than the
workspace last compiled, the application's start SHALL rebuild that
dependency, with the prebuilt dependency set present. Taking files from
the prebuilt set SHALL NOT make the workspace's older build pass as one
compiled from the current lock.

#### Scenario: a dependency whose lock entry moved rebuilds at the start {#sandbox/FR-303/S1}

- **WHEN** a workspace compiled a dependency at one version, its lock then moved to another version, and the prebuilt set holds a build of the new version
- **THEN** the application's start compiles
- **AND** the dependency it built is the version the lock names

#### Scenario: a build already merged with the prebuilt one rebuilds at the start {#sandbox/FR-303/S2}

- **WHEN** an earlier start merged the prebuilt build's files into that workspace's older build
- **THEN** the application's start compiles
- **AND** the dependency it built is the version the lock names

#### Scenario: a parent of a dependency fetched under an unchanged lock compiles against it {#sandbox/FR-303/S3}

- **WHEN** a workspace's lock already names a dependency's new version while the workspace holds the old one, and another dependency uses a macro of it
- **THEN** the application's start compiles
- **AND** the other dependency's compiled code holds the new version's expansion

### Requirement: `sandbox/FR-304` — an application that exits or never answers settles its sandbox as failed for the tenant

When a sandbox's application exits after the platform started it, or does
not answer on the address the edge dials before the start's deadline, the
platform SHALL record the sandbox `failed` with a cause the tenant owns,
not one the host owns, and SHALL record the end of the application's log
beside it. The gateway's report SHALL name that sandbox a fault while its
compute still runs. The platform SHALL NOT start that application again
until something moves the sandbox out of `failed`.

#### Scenario: an application that exits after its start settles failed with its log {#sandbox/FR-304/S1}

- **WHEN** a visitor's wake starts a running sandbox's application and the application process exits
- **THEN** the sandbox is recorded `failed` with a cause that is not a host cause
- **AND** its failure detail says the application exited and holds the end of the application's log

#### Scenario: an application that never answers settles failed with its log {#sandbox/FR-304/S2}

- **WHEN** a restart starts an application that keeps running and does not answer before the deadline
- **THEN** the sandbox is recorded `failed` with a cause that is not a host cause
- **AND** its failure detail says the application did not answer and holds the end of the application's log

#### Scenario: the gateway reports a settled application failure as a fault {#sandbox/FR-304/S3}

- **WHEN** the gateway reports on an environment whose sandbox settled `failed` this way while its compute runs
- **THEN** the report's state is `failed`

#### Scenario: a settled application failure is not started again {#sandbox/FR-304/S4}

- **WHEN** a restart is due for a sandbox that settled `failed` this way
- **THEN** nothing runs in the sandbox
- **AND** the sandbox stays `failed`

#### Scenario: one poll that finds nothing running does not settle a start failed {#sandbox/FR-304/S5}

- **WHEN** one poll during the start's hold finds no application process and the next finds the application answering
- **THEN** the start succeeds
- **AND** the sandbox stays `running`

### Requirement: `sandbox/FR-305` — a failed sandbox or one stuck starting alerts the operators

Each minute the platform SHALL count the sandboxes recorded `failed` by a
host cause and those recorded `starting` for longer than the start's
hold, and SHALL keep one operator alert firing while either count is
above zero. A sandbox recorded `failed` by the tenant's cause, such as
`:application_failed`, SHALL NOT be counted. The alert SHALL name both
counts. A change in the counts SHALL resolve the alert and fire one that
names the new counts, and counts of zero SHALL resolve it.

#### Scenario: a failed sandbox and one starting past the hold are counted {#sandbox/FR-305/S1}

- **WHEN** one sandbox is recorded `failed` by a host cause, one `failed` with `:application_failed`, and another has been `starting` for longer than the hold
- **THEN** the count names one failed and one stuck sandbox
- **AND** a sandbox that began starting within the hold is not counted

#### Scenario: a stranded count fires an operator alert and none resolves it {#sandbox/FR-305/S2}

- **WHEN** a sandbox is recorded `failed` with `:application_failed`, then another is recorded `failed` by a host cause, then another stays `starting` past the hold, then the host-cause one is destroyed and the other is within the hold
- **THEN** the first count fires no alert
- **AND** the second fires one naming one failed sandbox
- **AND** the third resolves it and fires one naming one failed and one starting
- **AND** the fourth, with nothing stranded, resolves it and fires none

#### Scenario: the minute's application check moves the alert {#sandbox/FR-305/S3}

- **WHEN** the minute's application check runs while a sandbox is recorded `failed`
- **THEN** the stranded alert fires
- **AND** a check of one sandbox, for the edge's fallback, leaves the alert alone

### Requirement: `hosting/FR-007` - the sandboxes behaviour ships its test double

`lagrange_hosting` SHALL ship `Lagrange.Hosting.Sandboxes.Fake` under
`dev/fakes`, compiled in `:dev` and `:test` only. It SHALL implement every
callback of `Lagrange.Hosting.Sandboxes`. `fail_next_releases/3` SHALL make
that many following `release/1` calls for the ref return
`{:error, reason}`, then succeed; `:infinity` SHALL never succeed.
`running?/1` SHALL answer `false` only after a release succeeded. It SHALL
keep the `Lagrange.Fake` contract: its state belongs to the test process
that set it and to the processes whose `$callers` lead back to it.

#### Scenario: releases fail then succeed {#hosting/FR-007/S1}
- **GIVEN** the double configured and `fail_next_releases("sbx-1", 2, :boom)`
- **WHEN** `release("sbx-1")` is called three times
- **THEN** the first two return `{:error, :boom}` and the third `:ok`

#### Scenario: another test does not see the failure {#hosting/FR-007/S2}
- **GIVEN** one async test set `fail_next_releases("sbx-1", :infinity, :boom)`
- **WHEN** a second async test calls `release("sbx-1")`
- **THEN** it returns `:ok`

### Requirement: `sandbox/FR-310` — a caller that waits for a browser run's room names how long

A caller that opens a browser run SHALL be able to name the longest it waits for room on the host, and that wait SHALL replace the configured admission wait for that call only. A caller that names no wait SHALL wait as configured. A caller that names a wait SHALL NOT wait past what is left of its own budget.

#### Scenario: a caller's wait bounds the admission {#sandbox/FR-310/S1}

- **GIVEN** a configured admission wait of 15 minutes and a host with no room
- **WHEN** a caller asks for admission with a wait of 600 ms
- **THEN** the admission is refused after at least 600 ms and within seconds, not minutes

#### Scenario: a browser run passes its wait on, capped at its budget {#sandbox/FR-310/S2}

- **WHEN** a browser run is opened naming an admission wait
- **THEN** the admission is asked with that wait
- **AND** the render never passes a wait longer than what is left of its own budget

### Requirement: `sandbox/FR-312` — the mix commands of one sandbox run one at a time

The mix commands sent to one sandbox SHALL run one at a time, in the order they get the sandbox's turn, so two never race for one build directory. A command that is not a mix command, and a command for another sandbox, SHALL NOT wait for that turn. A mix command run while the same caller holds the turn SHALL run at once.

#### Scenario: two mix commands for one sandbox take turns {#sandbox/FR-312/S1}

- **WHEN** two mix commands are sent to one sandbox at the same time
- **THEN** the second starts only after the first ended

#### Scenario: other sandboxes and other commands do not wait {#sandbox/FR-312/S2}

- **GIVEN** a mix command holds a sandbox's turn, and runs a nested mix command itself
- **WHEN** a command that is not mix is sent to that sandbox, and a mix command to another sandbox
- **THEN** the nested command and both others run without waiting for the turn

### Requirement: `sandbox/FR-316` — an application's start runs its pending migrations after a live deployment

When the environment's last deployment went live and no deployment is under way, an application's start SHALL run the application's pending migrations before it serves, in the mix environment of what it serves: `prod` for a release start, the start's own for a source start. A compile that fails SHALL NOT stop the server from starting. A migration that fails SHALL NOT stop the start: the server SHALL start on the database as it is, the migration's output SHALL be left in the application's log, and once the application answers, the site's records SHALL carry one `migration_failed` record with the end of that output, credentials redacted, for the owner and the agent. Migrations that run longer than 300 s SHALL count as failed. A failed migration SHALL NOT settle the sandbox failed. The start SHALL return without waiting for the migrations. A start with no live deployment, or during a deployment, SHALL NOT migrate, and a start whose deployments cannot be read SHALL NOT migrate and SHALL say so in the application's log.

#### Scenario: a start after a live deployment migrates before it serves {#sandbox/FR-316/S1}

- **GIVEN** an environment whose last deployment went live
- **WHEN** its application starts
- **THEN** the application compiles, then migrates, then serves
- **AND** a release start migrates under `MIX_ENV=prod`, the environment its release was built in

#### Scenario: a migration that fails still serves the application and records the failure {#sandbox/FR-316/S2}

- **WHEN** the pending migrations fail at a start
- **THEN** the server starts and the sandbox stays `running`
- **AND** the application's log holds the migration's output
- **AND** once the application answers, one successful start record carries `migration_failed` and the output, with credentials redacted
- **AND** migrations still running after 300 s count as failed

#### Scenario: a compile that fails still starts the server {#sandbox/FR-316/S3}

- **WHEN** the compile before the migrations fails
- **THEN** no migration runs
- **AND** the server starts and shows the compile error as before

#### Scenario: a start with no live deployment does not migrate {#sandbox/FR-316/S4}

- **WHEN** an application starts in an environment never deployed, or with a deployment under way, or whose last deployment failed, or whose deployments cannot be read
- **THEN** no migration runs at the start

### Requirement: `sandbox/FR-317` — a dependency whose build failed is rebuilt once at the start

When an application's compile or launch at its start fails, before the server booted, naming a dependency whose build is broken, the start SHALL remove that dependency's builds, SHALL say so in the application's log, and SHALL run the step once more. A failure that names no dependency, or names one only after the server booted, SHALL NOT be retried.

#### Scenario: a broken dependency build is removed and the start runs again {#sandbox/FR-317/S1}

- **GIVEN** a workspace holding a build of dependency `foo` that fails
- **WHEN** the application starts
- **THEN** every build of `foo` is removed, other dependencies' builds are kept, and the step runs a second time
- **AND** the log names `foo`

#### Scenario: a failure that names no dependency runs once {#sandbox/FR-317/S2}

- **WHEN** the application's launch fails without naming a dependency, or names one only after the server booted
- **THEN** it is not run again and no build is removed

### Requirement: `sandbox/FR-318` — a workspace takes only a complete prebuilt set

The host's build of the prebuilt dependency set SHALL write a completion marker holding a checksum of the set's `mix.lock` after the set is complete. An application's start SHALL copy the prebuilt set into its workspace only when that marker exists and matches the set's `mix.lock`, and the workspace has no `mix.lock` or the same one, and SHALL say on its error output when it does not copy.

#### Scenario: a complete set is copied {#sandbox/FR-318/S1}

- **GIVEN** a prebuilt set whose marker matches its lock
- **WHEN** an application starts with an empty workspace build
- **THEN** the set's dependencies and builds are copied into the workspace

#### Scenario: a set with no marker, or a lock that moved, is not copied {#sandbox/FR-318/S2}

- **WHEN** the prebuilt set is missing, has no marker, its lock no longer matches its marker, or the workspace's lock differs from the set's
- **THEN** nothing is copied into the workspace
- **AND** the start says the set was not copied

### Requirement: `sandbox/FR-313` — sandbox starts are admitted a few at a time, and a busy host never fails a visitor's start

A node SHALL run at most a configured number (3 by default) of sandbox and application starts from its cold-start, capacity-wait, gateway-loss restart, application start and application restart jobs at once. A start over that number SHALL wait and stay queued, never fail. A waiting start with a lower priority number SHALL run first, a job's priority number falling by one for each minute since it was queued, and an application start SHALL run before a sandbox start of the same priority. A slot that frees SHALL go to a waiting start as soon as memory allows. When a memory floor is configured, a start SHALL wait while the host's available memory is under it, until its job was queued 5 minutes ago; then it SHALL start, and that SHALL be emitted and logged. Each start that waits SHALL be emitted as a telemetry event, and a log line SHALL mark when starts begin to wait. A visitor's start that fails by a host cause SHALL be recorded `starting` again with the failure cleared and retried with backoff, and only its last attempt SHALL leave it `failed`; a failure by the tenant's cause, and any start that is neither a visitor's nor owed, SHALL end at once.

#### Scenario: a start over the bound waits for a slot {#sandbox/FR-313/S1}

- **GIVEN** a bound of one and a start running
- **WHEN** another start arrives
- **THEN** it waits, and runs once the first ends

#### Scenario: a visitor's start goes first {#sandbox/FR-313/S2}

- **GIVEN** a bound of one, a start running, and a boot recovery's sandbox start, a visitor's sandbox start and a visitor's application start waiting, in that order
- **WHEN** the running start ends
- **THEN** the visitor's application start runs, then the visitor's sandbox start, then the boot recovery's
- **AND** a boot recovery's start queued 3 minutes ago runs before a visitor's queued now

#### Scenario: a start still waiting stays queued and is reported {#sandbox/FR-313/S3}

- **WHEN** a start waits past the gate's wait
- **THEN** its job snoozes rather than fails
- **AND** a `queued` telemetry event and a log line name its kind, its priority and the gate's counts
- **AND** a slot freed while memory was short goes to a waiting start once memory returns, before that start's wait ends

#### Scenario: a start waits while memory is short {#sandbox/FR-313/S4}

- **GIVEN** a memory floor of 2,048 MB and 512 MB available
- **WHEN** a start arrives with a slot free
- **THEN** its job snoozes, and the log names the available memory and the floor
- **AND** a start whose job was queued 5 minutes ago starts, and a `floor_passed` telemetry event and a log line say so

#### Scenario: a visitor's start that fails for the host is retried {#sandbox/FR-313/S5}

- **WHEN** a visitor's start fails with `:mechanism_error` before its last attempt
- **THEN** the sandbox reads `starting` with no failure reason and the job is retried
- **AND** a retry that succeeds leaves it `running`, and a failure on the last attempt leaves it `failed`
- **AND** a failure by the tenant's cause, or a warm start's failure, leaves it `failed` at once
- **AND** an owed relaunch requested beside a visitor's start keeps its own 20 attempts

### Requirement: `sandbox/FR-307` — a placement whose holder is gone gives its room back

The platform SHALL release, within one reconciliation interval, every active placement whose sandbox record is missing or settled, whichever mechanism launched it. A placement with no sandbox record SHALL be released once its holder has not renewed it for the lease period. The release SHALL run on every reconciliation, including one where a mechanism cannot be listed, and on every platform boot. A placement whose record is live SHALL be kept.

#### Scenario: a failed record's placement {#sandbox/FR-307/S1}
- **GIVEN** an active placement of 768 MB whose sandbox record reads `failed`
- **WHEN** the sweep runs
- **THEN** the placement is inactive and its gateway reserves 768 MB less

#### Scenario: a run whose holder died without releasing {#sandbox/FR-307/S2}
- **GIVEN** an active placement with no sandbox record, last renewed longer ago than the lease period
- **WHEN** the sweep runs
- **THEN** the placement is released

#### Scenario: a renewed run is kept {#sandbox/FR-307/S3}
- **GIVEN** a browser run admitted and alive past several lease periods
- **WHEN** the sweep runs
- **THEN** its placement is still active

#### Scenario: a mechanism that does not place {#sandbox/FR-307/S4}
- **GIVEN** a placement made under the BEAM mechanism, and a platform configured with a mechanism that does not place, whose record now reads `stopped`
- **WHEN** the platform boots, and when `release/3` is called for it
- **THEN** the placement is released

#### Scenario: a live sandbox survives a platform boot {#sandbox/FR-307/S5}
- **GIVEN** a gateway-launched sandbox whose record reads `running` and whose placement is active
- **WHEN** the platform boots with a mechanism that does not place
- **THEN** its placement is still active

#### Scenario: reconciliation that cannot list {#sandbox/FR-307/S6}
- **GIVEN** a mechanism whose listing raises, and a placement whose record reads `failed`
- **WHEN** reconciliation runs
- **THEN** the placement is released

### Requirement: `sandbox/FR-308` — a run refused for room first frees dead holders and names the living ones

An admission that finds no room SHALL release dead placements before waiting. A refusal SHALL log the gateway, the memory asked for, and how many placements hold how much of it since when.

#### Scenario: room held by a dead run {#sandbox/FR-308/S1}
- **GIVEN** a local gateway whose free memory is below a run's need only because of an expired run-backed placement
- **WHEN** the run is admitted
- **THEN** it is placed without waiting for the next reconciliation

#### Scenario: a refusal names the holders {#sandbox/FR-308/S2}
- **GIVEN** a local gateway full of live placements
- **WHEN** an admission's wait ends without room
- **THEN** it answers `{:error, :no_capacity}` and a warning names the gateway, the MB asked, the count and MB of active placements, and the oldest placement's time

### Requirement: `sandbox/FR-309` — a gateway's reserved memory equals its live placements

Each reconciliation SHALL set a gateway's reserved memory to the sum of its active placements, under the gateway's row lock, and SHALL log the difference when it corrects one.

#### Scenario: a counter that drifted {#sandbox/FR-309/S1}
- **GIVEN** a gateway reserving 3828 MB with active placements summing to 1536 MB
- **WHEN** reconciliation runs
- **THEN** the gateway reserves 1536 MB and a warning names the 2292 MB corrected

### Requirement: `sandbox/FR-337` — a gateway-client sandbox is placed on a remote gateway first

A sandbox launched through a host's gateway SHALL be placed on an available
remote gateway whose link has answered, the one with the most free memory,
and on the platform host's own gateway only when no remote gateway has room
for it. When no gateway has room, idle sandboxes SHALL be stopped on the
remote gateways first, as `sandbox/FR-325` orders them, and on the platform
host only when that freed no room. A remote gateway whose link has not
answered SHALL take no placement. A sandbox running in the platform node's
own host SHALL be placed on the platform host's gateway only. Every request
about a sandbox SHALL reach the gateway its placement names.

#### Scenario: remote while it has room, then local {#sandbox/FR-337/S1}
- **GIVEN** a remote gateway with room for two sandboxes, its link answered, and a platform gateway with room for three
- **WHEN** three gateway-client sandboxes start
- **THEN** the first two are placed on the remote gateway and the third on the platform gateway

#### Scenario: eviction follows the same order {#sandbox/FR-337/S2}
- **GIVEN** both gateways full, the remote one of idle previews or of busy ones, the platform one of idle previews
- **WHEN** a gateway-client sandbox starts
- **THEN** with idle previews on the remote gateway, one of them is stopped and the start is placed there, and nothing on the platform gateway is stopped
- **AND** with only busy sandboxes on the remote gateway, an idle preview on the platform gateway is stopped and the start is placed there

#### Scenario: no placement before the link answers {#sandbox/FR-337/S3}
- **GIVEN** a remote gateway with room whose link has not answered
- **WHEN** a gateway-client sandbox starts
- **THEN** it is placed on the platform gateway

### Requirement: `sandbox/FR-338` — a remote sandbox's service answers at its gateway's link address

The address the platform records and routes to for a sandbox placed on a
remote gateway SHALL name that gateway's address on the private link in
place of loopback, with the same port. The gateway host SHALL forward those
ports from the link to its loopback, for the platform's link addresses only.

#### Scenario: the address names the link {#sandbox/FR-338/S1}
- **GIVEN** a sandbox placed on the remote gateway reached at `acme-gw@10.77.0.2`, and one on the platform gateway
- **WHEN** each one's service address is answered as `127.0.0.1:41000`
- **THEN** the remote one is recorded as `10.77.0.2:41000` and the local one as `127.0.0.1:41000`

### Requirement: `sandbox/FR-339` — a remote gateway runs its own gateway over the platform's workspace

A remote gateway host SHALL run the ex_sandbox gateway release the platform
locks, as its gateway account, with the platform's workspace root bound at
the same path into that unit alone. The workspace SHALL reach it over the
private link only, exported to that host's link address alone, every request
acting as the platform account. The gateway account's subordinate id range
SHALL equal the platform account's, and no other account on the gateway host
SHALL hold ids in it. The platform host's own gateway unit SHALL bind nothing.

#### Scenario: the remote unit binds the workspace, the platform's binds nothing {#sandbox/FR-339/S1}
- **GIVEN** the gateway unit rendered for the platform host and for a remote gateway account `acme-gw`
- **WHEN** each unit is read
- **THEN** the remote one runs as `acme-gw`, binds the mounted export at `/var/lib/acme/tenants` and requires that mount
- **AND** the platform one runs as `acme` and binds nothing

### Requirement: `sandbox/FR-340` — a remote sandbox reaches its database at the platform's socket path

A remote gateway host SHALL serve the platform's sandbox pooler at the same
socket path the platform host serves it, relayed over the private link to the
pooler's link address, so a sandbox reads the same database address wherever
it is placed and moves between hosts with its workspace unchanged.

#### Scenario: the relay listens at the platform's socket path and forwards over the link {#sandbox/FR-340/S1}
- **GIVEN** the relay unit rendered for a remote gateway of product `acme` whose platform link address is `10.77.0.1`
- **WHEN** the unit is read
- **THEN** it listens at `/run/acme-db/.s.PGSQL.6432` and forwards to `10.77.0.1:6432`
- **AND** it keeps its socket directory across restarts, so a running sandbox's bind still holds the socket

### Requirement: `sandbox/FR-343` - a gateway runs a few launches at once

A gateway SHALL run at most a configured number of sandbox launches at once, each counted from its placement until the sandbox answers or its launch fails. A launch that answers SHALL be counted for no less than the pressure window (ten seconds) from its placement; a failed launch SHALL free its slot at once. A launch past the limit SHALL wait in the capacity queue in arrival order and the person SHALL see their preview as starting, never as a failure. A launch that ends SHALL wake the next waiting one.

#### Scenario: a burst of launches is spread out {#sandbox/FR-343/S1}
- **GIVEN** a limit of two and a gateway with room for five
- **WHEN** five launches start within one second
- **THEN** no more than two are launching at any moment, and all five end up running

#### Scenario: an ended launch lets the next one in {#sandbox/FR-343/S2}
- **GIVEN** a limit of one, one launching and one waiting
- **WHEN** the launching one answers twelve seconds after its placement
- **THEN** the waiting one is placed without waiting for the queue's next poll

#### Scenario: a failed launch frees its slot {#sandbox/FR-343/S3}
- **GIVEN** a limit of one, one launching and one waiting
- **WHEN** the launching one fails
- **THEN** the waiting one launches, and the failed one's preview shows its failure

#### Scenario: a fast launch holds its slot for the pressure window {#sandbox/FR-343/S4}
- **GIVEN** a limit of one, one launching and one waiting
- **WHEN** the launching one answers at 2 seconds
- **THEN** at 4 seconds the waiting one still waits, and it is placed once 10 seconds have passed

### Requirement: `sandbox/FR-342` — a workspace is the platform account's again before a remote start

Before a sandbox starts on a remote gateway, the platform host SHALL give the
entries of its workspace that a local start handed to the sandbox uid back to
the platform account, which the gateway acts as over NFS. A host without the
helper, or a helper that refuses, SHALL NOT stop the start: the platform logs
it and starts the sandbox. A local start SHALL keep handing the entries to the
sandbox uid.

#### Scenario: a workspace handed off locally starts remotely {#sandbox/FR-342/S1}

- **WHEN** a sandbox whose workspace entries belong to its sandbox uid is
  launched on a remote gateway
- **THEN** the platform runs the gateway role's helper on that workspace
  through `sudo -n` before the launch

#### Scenario: no helper, no change {#sandbox/FR-342/S2}

- **WHEN** the helper is absent or the sandbox has no workspace
- **THEN** the start goes on as before

### Requirement: `sandbox/FR-321` — a publish that finds no room waits for it

When a deployment's build phase cannot get a sandbox because the host has no room (`no_capacity`), the deployment SHALL enter the `awaiting_capacity` phase, record when it entered it (`sandbox/FR-257`), and retry until room appears or a configured deadline passes (30 minutes by default). When room appears, it SHALL go on from its build phase. When the deadline passes, it SHALL fail with `no_capacity`. A cancel SHALL end it with `cancelled`. In every case the version that was serving SHALL keep serving. Any other reason a sandbox is unavailable SHALL fail the deployment as before.

Evidence: [2026-11-30-take-the-waits-off-the-build-path](../../changes/archive/2026-11-30-take-the-waits-off-the-build-path/specs/hosting/spec.md). Axonn production deployment `01a1f330`, 2026-11-19, rolled back in its build phase with `sandbox_unavailable no_capacity`.

#### Scenario: room appears, the publish goes on {#sandbox/FR-321/S1}

- **WHEN** the build finds no room, and room appears 4 minutes later
- **THEN** the deployment records `awaiting_capacity` for those 4 minutes and then completes

#### Scenario: no room by the deadline {#sandbox/FR-321/S2}

- **WHEN** no room appears before the deadline
- **THEN** the deployment fails with `no_capacity`, and the serving version still answers

#### Scenario: a cancelled wait {#sandbox/FR-321/S3}

- **WHEN** the deployment is cancelled while it is in `awaiting_capacity`
- **THEN** it ends with `cancelled`, and no retry runs after it

### Requirement: `sandbox/FR-322` — a browser sandbox reserves what it uses

A sandbox with no environment, such as a browser, SHALL reserve its measured amount by the same rule as every sandbox: the p95 of its readings ×1.25, with the floor and its cap. With no readings, it SHALL reserve its cap.

Evidence: [2026-11-30-take-the-waits-off-the-build-path](../../changes/archive/2026-11-30-take-the-waits-off-the-build-path/specs/hosting/spec.md). Axonn production, 2026-11-19. A capture asked for its cap of 3072 MB on a gateway with 185 MB free, and waited 15 minutes.

#### Scenario: a browser with readings reserves its p95 {#sandbox/FR-322/S1}

- **WHEN** a browser's p95 reading is 600 MB and its cap is 3072 MB
- **THEN** its admission reserves 750 MB

#### Scenario: a browser without readings reserves its cap {#sandbox/FR-322/S2}

- **WHEN** a browser has no readings
- **THEN** its admission reserves its cap

### Requirement: `sandbox/FR-323` — a queued start nobody asked for again is withdrawn

A record that has been `starting` for longer than a configured bound (15 minutes by default) SHALL be set `stopped` with the reason `start_withdrawn`, and its `AwaitCapacity` job, if any, SHALL be cancelled, when no request reached the record within that bound or no start job is queued, scheduled, running or retrying for it. `start_withdrawn` is not a failure and never the tenant's: a visitor's next request starts the record again (`sandbox/FR-313`). A record that a request reached within the bound keeps its place in the queue.

Evidence: [2026-11-30-take-the-waits-off-the-build-path](../../changes/archive/2026-11-30-take-the-waits-off-the-build-path/specs/hosting/spec.md). Axonn production, 2026-11-19 10:37 UTC. 33 records were `starting`, each with a scheduled `AwaitCapacity` job and no placement: 27 development previews and 6 on-demand production applications, created between 2026-09-21 and 2026-11-17. Each wake rechecks all of them while 16 running applications hold the gateway.

#### Scenario: a start nobody waits for is withdrawn {#sandbox/FR-323/S1}

- **WHEN** a record has waited in `starting` for 20 minutes and no request reached it in the last 15
- **THEN** it reads `stopped` with `start_withdrawn`, its `AwaitCapacity` job is cancelled, and the next request to it queues a fresh start

#### Scenario: a start a visitor waits for stays queued {#sandbox/FR-323/S2}

- **WHEN** a record has waited in `starting` for 20 minutes and a request reached it 2 minutes ago
- **THEN** it stays `starting` and its job stays scheduled

#### Scenario: a start with no job is withdrawn {#sandbox/FR-323/S3}

- **WHEN** a record has been `starting` for 20 minutes and no job exists for it
- **THEN** it reads `stopped` with `start_withdrawn`

### Requirement: `sandbox/FR-346` — a proof over a resolved merge records its version

When a proof passes while the workspace is in the middle of a merge, and
no conflicted file holds a conflict marker, the platform SHALL conclude
the merge with a commit and record that commit and its tree as the
environment's proven version. When a conflicted file still holds a
marker, the merge SHALL stay in progress and no version SHALL be recorded.

#### Scenario: a resolved merge is concluded and recorded {#sandbox/FR-346/S1}
- **GIVEN** a workspace in a merge whose conflicted file has been resolved
- **WHEN** a proof passes
- **THEN** the merge is concluded by a two-parent commit and the environment's proven commit and tree are that commit's

#### Scenario: a marker left keeps the merge {#sandbox/FR-346/S2}
- **GIVEN** a workspace in a merge whose conflicted file still holds its markers
- **WHEN** a proof passes
- **THEN** the merge is still in progress and the environment has no proven commit

### Requirement: `sandbox/FR-320` - a waiting start fits by what its placement would reserve

The capacity wait SHALL decide whether a waiting start has room by the
memory its placement would reserve on launch, the same amount the
placement step reserves, and SHALL NOT decide it by the sandbox's memory
cap.

#### Scenario: a start whose cap does not fit but whose reservation does {#sandbox/FR-320/S1}
- **GIVEN** an available gateway of 2000 MB with 1500 MB reserved, and a waiting sandbox with a 1536 MB cap whose environment's readings put its reservation at 256 MB
- **WHEN** the capacity wait checks for room
- **THEN** it finds room for the sandbox, while a bare request for 1536 MB finds none
