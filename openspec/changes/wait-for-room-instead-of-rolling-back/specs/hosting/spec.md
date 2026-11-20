## ADDED Requirements

### Requirement: `sandbox/FR-324` — a deploy's build waits for room on the host instead of failing

When a deploy's build finds no gateway with room for the target's
sandbox, the build SHALL wait for room, up to the admission wait, and
SHALL go on as soon as the sandbox starts. While it waits, the
deployment SHALL read `building` with the time the wait began and a
detail that says it is waiting for room on the host. A build that ends
its wait SHALL clear both.

#### Scenario: a build placed once room frees goes on {#sandbox/FR-324/S1}
- **GIVEN** one gateway with no room for the target's reservation, nothing on it the platform may stop, and a deploy of that target
- **WHEN** the build starts, and a placement on the gateway is released within the admission wait
- **THEN** the build's sandbox starts and the build goes on with it
- **AND** the deployment is never `rolling_back` or `rolled_back` for want of room

#### Scenario: the row says the build is waiting {#sandbox/FR-324/S2}
- **GIVEN** the fixture of S1 before any placement is released
- **WHEN** the deployment row is read during the wait
- **THEN** it reads `building`, with the wait's start time set and a detail naming "waiting for room on the host"
- **AND** once the build goes on, both are clear

### Requirement: `sandbox/FR-325` — a start short of memory stops idle previews of any owner first

When a sandbox start, a deploy's build included, needs memory no gateway
in its reach has, the platform SHALL at once stop running on-demand
sandboxes of any owner that have served no request and changed no state
for the idle window (10 minutes by default), one never visited first and
then the least recently visited, one at a time until the start fits,
before it stops any always-running sandbox (`sandbox/FR-329`). It SHALL
NOT stop the sandbox being placed or one inside its idle window, and
SHALL stop none while the request-activity signal is not fresh. Each
stop SHALL be recorded in the sandbox's operation log as an eviction
naming the memory it freed and the start it made room for, and SHALL
raise no stop notification.

#### Scenario: idle previews go first, least recently visited first {#sandbox/FR-325/S1}
- **GIVEN** a full gateway holding an always-running sandbox idle for 10 hours and on-demand sandboxes of other owners idle for 30 minutes, 90 minutes, and never visited
- **WHEN** a start needs the memory of one sandbox
- **THEN** the never-visited preview is stopped, and on the next such start the one idle for 90 minutes
- **AND** the always-running sandbox keeps running, and each stop's operation record reads "evicted" with the megabytes freed

#### Scenario: what is never stopped {#sandbox/FR-325/S2}
- **GIVEN** a full gateway holding an on-demand sandbox visited 2 minutes ago, an always-running one visited 5 minutes ago, and the sandbox being placed
- **WHEN** the start makes room
- **THEN** none of them is stopped
- **AND** with idle on-demand sandboxes but no request-activity scrape within twice its interval, none is stopped either

### Requirement: `sandbox/FR-326` — a build that never found room is queued and resumes

A build whose wait for room runs out SHALL end the deployment `queued`,
with the build as its phase and an output naming the wait and the
memory it needed, and SHALL leave the environment serving what it served
before. The platform SHALL admit a new deployment of the same commit
into the environment once a gateway has room for it, unless a newer
deployment of that environment was admitted after the queued one. A
build interrupted by a platform restart while waiting SHALL end
`queued` in the same way.

#### Scenario: a wait that runs out ends queued, not rolled back {#sandbox/FR-326/S1}
- **GIVEN** one gateway with no room for the target's reservation and an admission wait of 1 s
- **WHEN** a deploy's build waits past it
- **THEN** the deployment ends `queued` with phase `build` and an output naming the wait and the megabytes
- **AND** it never reads `rolling_back`, and the environment's pinned artifact is unchanged

#### Scenario: room appearing resumes the deploy {#sandbox/FR-326/S2}
- **GIVEN** the queued deployment of S1
- **WHEN** a placement on the gateway is released
- **THEN** a new deployment of the same commit into the same environment is admitted
- **AND** the queued row stays `queued`

#### Scenario: a newer deploy supersedes the queued one {#sandbox/FR-326/S3}
- **GIVEN** the queued deployment of S1, then a newer deployment of the environment admitted
- **WHEN** room appears
- **THEN** no further deployment is admitted for the queued one

#### Scenario: a restart during the wait queues the deploy {#sandbox/FR-326/S4}
- **GIVEN** a deployment whose build is waiting for room
- **WHEN** its build step is run again as interrupted by a restart
- **THEN** the deployment ends `queued`, not `rolled_back`

### Requirement: `sandbox/FR-327` — a start stuck with no placement is failed with its reason

Each minute, before the stranded sandboxes are counted, the platform
SHALL move to `failed` every sandbox record of a placed mechanism that
has read `starting` for longer than the start's hold while it holds no
active placement and no capacity wait is queued for it, with a timeout
reason and a detail naming the time it began starting and that it had
no placement and no wait. It SHALL leave every other `starting` record
as it is.

#### Scenario: a stale start is failed with its reason {#sandbox/FR-327/S1}
- **GIVEN** a gateway-mechanism sandbox record `starting` since two months ago, with no active placement and no capacity wait
- **WHEN** the minute's check runs
- **THEN** the record reads `failed` with reason `timeout` and a detail naming its start time, "no placement" and "no capacity wait"

#### Scenario: starts on their way are left alone {#sandbox/FR-327/S2}
- **GIVEN** `starting` records past the hold that hold an active placement, or have a capacity wait queued, or belong to a mechanism that is not placed, and one `starting` within the hold
- **WHEN** the minute's check runs
- **THEN** each still reads `starting`

### Requirement: `sandbox/FR-328` — the capacity view sets each gateway's reserved memory beside its measured memory

The capacity view SHALL give, for each gateway, its reserved and total
memory in megabytes and its latest measured memory with the time it was
read, and SHALL give no measured memory for a gateway with no reading.

#### Scenario: reserved and measured side by side {#sandbox/FR-328/S1}
- **GIVEN** a gateway with 5208 MB reserved of 5459 MB and a latest reading of 2.3 GB taken a minute ago
- **WHEN** the capacity view is read
- **THEN** its measure for the gateway gives 5208, 5459, the reading's bytes and its time

#### Scenario: a gateway never measured {#sandbox/FR-328/S2}
- **GIVEN** a gateway with no reading
- **WHEN** the capacity view is read
- **THEN** its measure gives the reserved and total memory and no measured memory
