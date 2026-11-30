## ADDED Requirements

### Requirement: `coding-loop/FR-1618` - `inbox --wait` blocks until an item for the caller opens, from a durable cursor

`mix lagrange.loop inbox --for ADDRESSEE --wait SECONDS [--client NAME]` SHALL return as soon as an item addressed to ADDRESSEE opens or changes after the cursor of (ADDRESSEE, NAME), print those items, and move the cursor past them; it SHALL exit 0 printing no item when SECONDS pass with none. The cursor SHALL be a row of the loop store, so that a call from a new session with the same client name reads only what the last call did not print. `--from-start` SHALL print every open item and set the cursor. The watch SHALL serve the same call to its MCP clients.

#### Scenario: a wait returns at the first new item {#coding-loop/FR-1618/S1}
- **GIVEN** a cursor for (orchestrator, dev2) past every open item
- **WHEN** `inbox --for orchestrator --wait 600 --client dev2` runs and an item for the orchestrator opens 5 s later
- **THEN** the call returns within 20 s, prints that item only, and the cursor names it

#### Scenario: a new session reads from the old cursor {#coding-loop/FR-1618/S2}
- **GIVEN** a call that printed items A and B and ended, and item C opened after it
- **WHEN** another process calls `inbox --for orchestrator --wait 1 --client dev2`
- **THEN** it prints C only

#### Scenario: a wait that times out prints nothing and exits 0 {#coding-loop/FR-1618/S3}
- **GIVEN** no item past the cursor
- **WHEN** `inbox --for orchestrator --wait 2` runs
- **THEN** it exits 0 after about 2 s with no item printed, and the cursor is unchanged

### Requirement: `coding-loop/FR-1619` - a lane's end is an inbox item

At each tick the watch SHALL read every lane record (`coding-loop/FR-831`) with no end recorded, and SHALL open one item keyed `lane:NAME`, addressed to the orchestrator, when the lane's report holds a line matching `^[A-Z0-9]+-(DONE|FAILED)\b` (the last such line), or when the lane's process is gone and its report holds no such line (reason `lane_gone`). The item SHALL name the report path, the marker line or `lane_gone`, and the branch tip the report names, and the record SHALL get its end time. A lane whose process still runs and whose report has no marker SHALL open nothing.

#### Scenario: a done marker opens one item {#coding-loop/FR-1619/S1}
- **GIVEN** a lane record for `x-1128` whose report ends with `X-DONE 0af406e6c`
- **WHEN** two ticks run
- **THEN** one item `lane:x-1128` is open for the orchestrator naming `X-DONE 0af406e6c` and the report path, and the record has an end time

#### Scenario: a lane that died without a marker is named {#coding-loop/FR-1619/S2}
- **GIVEN** a lane record whose pid no longer runs and whose report has no marker line
- **WHEN** a tick runs
- **THEN** one item `lane:NAME` with reason `lane_gone` opens

#### Scenario: a running lane opens nothing {#coding-loop/FR-1619/S3}
- **GIVEN** a lane record whose pid runs and whose report holds `## Hand-back` but no marker
- **WHEN** a tick runs
- **THEN** no item opens

### Requirement: `coding-loop/FR-1620` - host faults and check-host run ends are inbox items

The watch SHALL open one item per new fault, addressed to the orchestrator and keyed by its subject: `unit:HOST:ACCOUNT:UNIT` for a failed system or user unit on a host of the fleet file that the host profile's `ignore_units:` does not list; `lander:REPO` for a land queue holding an entry older than its settle window and maximum wait with no lander process alive; `gate:RUN` for a recorded check-host run (a run id in a lane record or the orchestrator ledger) whose `lagrange-lane-gate REPO status RUN` reports it ended, with its exit and seat; and `host_unreachable:HOST` when a host does not answer within 20 s. An item SHALL close on the first tick that finds its fault gone, and a closed fault key SHALL NOT open again within one hour.

#### Scenario: a failed user unit opens one item and closes when it recovers {#coding-loop/FR-1620/S1}
- **GIVEN** a fleet with host H whose fake unit list reports `lagrange-answer@x.service` failed for account dev1
- **WHEN** two ticks run, then the unit list reports no failed unit and a tick runs
- **THEN** one item `unit:H:dev1:lagrange-answer@x.service` opened and is closed after the third tick

#### Scenario: an ignored unit and an unreachable host {#coding-loop/FR-1620/S2}
- **GIVEN** host H's profile lists `docker.service` under `ignore_units:` and its unit list reports only that unit failed, and host K does not answer
- **WHEN** a tick runs
- **THEN** no unit item opens for H and one item `host_unreachable:K` opens

#### Scenario: a queue with no lander is named {#coding-loop/FR-1620/S3}
- **GIVEN** a land queue whose oldest entry is older than settle and maximum wait and no lander lock with a live holder
- **WHEN** a tick runs
- **THEN** one item `lander:REPO` opens naming the oldest entry and its age

#### Scenario: a recorded check-host run that ended is named {#coding-loop/FR-1620/S4}
- **GIVEN** a lane record naming run id R and a fake `lagrange-lane-gate` whose `status R` prints `exit 0`
- **WHEN** a tick runs
- **THEN** one item `gate:R` opens with exit 0, and a later tick opens no other
