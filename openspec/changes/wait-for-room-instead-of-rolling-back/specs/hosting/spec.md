## ADDED Requirements

### Requirement: `sandbox/FR-324` — a deploy's build waits for room on the host instead of failing

When a deploy's build finds no gateway with room for the target's
sandbox, the build SHALL wait for room, up to the admission wait, and
SHALL go on as soon as the sandbox is placed. While it waits, the
deployment SHALL read `building` with the time the wait began and a
detail that says it is waiting for room on the host and names the
memory it needs. A build that ends its wait and goes on SHALL clear
both.

#### Scenario: a build placed once room frees goes on {#sandbox/FR-324/S1}
- **GIVEN** one gateway with no room for the target's reservation and a deploy of that target
- **WHEN** the build starts, and a placement on the gateway is released within the admission wait
- **THEN** the build places the sandbox and the deployment moves on to `migrating`
- **AND** the deployment is never `rolling_back` or `rolled_back`

#### Scenario: the row says the build is waiting {#sandbox/FR-324/S2}
- **GIVEN** the fixture of S1 before any placement is released
- **WHEN** the deployment row is read during the wait
- **THEN** it reads `building`, with the wait's start time set and a detail naming "waiting for room on the host" and the megabytes needed
- **AND** once the build goes on, both are clear

### Requirement: `sandbox/FR-325` — a waiting build stops its owner's idle previews to make room

While a deploy's build waits for room, the platform SHALL stop the
running sandboxes of the deploying owner's on-demand environments that
have served no request and changed no state for the idle window
(10 minutes by default), the longest idle first, one at a time until the
build fits, and SHALL add each stopped environment to the deployment's
wait detail. It SHALL NOT stop an always-running sandbox, another
owner's sandbox, or the target's own, and SHALL stop none while the
request-activity signal is not fresh.

#### Scenario: idle previews are stopped until the build fits {#sandbox/FR-325/S1}
- **GIVEN** a gateway with no room for a 768 MB build, and three running on-demand sandboxes of the deploying owner, idle for 90, 40 and 20 minutes and reserving 768 MB each
- **WHEN** the build begins to wait
- **THEN** the sandbox idle for 90 minutes is stopped and the build is placed
- **AND** the other two keep running, and the deployment's wait detail names the stopped environment

#### Scenario: what is never stopped {#sandbox/FR-325/S2}
- **GIVEN** a gateway with no room, an always-running sandbox of the owner idle for an hour, another owner's on-demand sandbox idle for an hour, and the owner's on-demand sandbox that served a request 2 minutes ago
- **WHEN** the build waits
- **THEN** none of them is stopped
- **AND** with an idle on-demand sandbox of the owner but no request-activity scrape within twice its interval, that one is not stopped either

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
