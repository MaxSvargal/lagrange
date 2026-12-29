## MODIFIED Requirements

### Requirement: `sandbox/FR-230` — retention is bounded and stated

Snapshots SHALL be kept per environment to a declared depth and reaped past it,
in the sweep `Axonn.Hosting.ReapStorage` already runs rather than under a second
scheduler.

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

### Requirement: `sandbox/FR-104` — a failed deployment restores the previous artifact, unwinds only what it applied, and says which phase failed

A deployment that fails SHALL re-pin the artifact the environment pinned before
it, and SHALL re-apply that artifact to the environment.

A deployment that applied migrations SHALL unwind **exactly the migration
versions it applied** and no others.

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

### Requirement: `sandbox/FR-255` — the application's sandbox image carries only what the application needs

The image an application's sandbox runs from SHALL carry what the generated
application needs to compile, test and serve: its language runtime, its build
tools and its pre-fetched dependencies. Tools the platform offers its roles --
a browser for screenshots, or any other development or test tool the
application does not itself run -- SHALL be platform services reached from
outside the sandbox, and SHALL NOT be installed in the image.

The image SHALL be built on the slim variant of its pinned language base, and
SHALL NOT store a second copy of any layer's files to change their owner.

#### Scenario: the image recipe names a slim base and no browser {#sandbox/FR-255/S1}

- **WHEN** the recipe the platform builds the application's sandbox image from
  is read
- **THEN** its base is the slim variant of the pinned language image
- **AND** it installs no browser and no browser fonts, and rewrites no tree's
  ownership in a layer of its own
- **AND** its package and dependency downloads use build caches that are not
  stored in the image
