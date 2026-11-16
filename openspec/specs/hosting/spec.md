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
