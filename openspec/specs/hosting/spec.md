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
