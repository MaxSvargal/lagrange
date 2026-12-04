## MODIFIED Requirements

### Requirement: `sandbox/FR-325` — a start short of memory stops idle previews of any owner first

When a sandbox start, a deploy's build included, needs memory no gateway
in its reach has, the platform SHALL at once stop running on-demand
sandboxes of any owner that have served no request and changed no state
for the idle window (10 minutes by default), one never visited first and
then the least recently visited, one at a time until the start fits,
before it stops any always-running sandbox (`sandbox/FR-329`). It SHALL
NOT stop the sandbox being placed or one inside its idle window, and
SHALL stop none while the request-activity signal is not fresh. Whatever
the idle windows are set to, it SHALL NOT stop a sandbox, on-demand or
always-running, that started, changed state or served a request within
the eviction floor (5 minutes by default, `LAGRANGE_EVICT_FLOOR_MS`); the
window applied is the longer of the configured window and the floor. A
start that finds no candidate SHALL wait for room and SHALL NOT stop a
sandbox inside the floor. Each stop SHALL be recorded in the sandbox's
operation log as an eviction naming the memory it freed and the start it
made room for, and SHALL raise no stop notification.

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

#### Scenario: nothing inside the floor is stopped, with the idle windows at zero {#sandbox/FR-325/S3}
- **GIVEN** both idle windows set to 0, and a full gateway holding sandboxes that have just started and were never visited
- **WHEN** a start needs the memory of one sandbox
- **THEN** none of them is stopped
- **AND** on a full gateway of previews visited 1 and 3 minutes ago and one just started, none is stopped until the one visited 3 minutes ago is last visited more than 5 minutes ago, and then only that one

#### Scenario: a window longer than the floor still decides {#sandbox/FR-325/S4}
- **GIVEN** a floor of 1 minute, an idle window of 30 minutes, and a full gateway of previews visited 2, 20 and 40 minutes ago
- **WHEN** a start needs the memory of one sandbox
- **THEN** only the preview visited 40 minutes ago is stopped

### Requirement: `sandbox/FR-329` — a start short of memory stops idle production apps, the lowest plan first

When a sandbox start, a deploy's build included, still needs memory after
every idle on-demand sandbox in its reach is stopped (`sandbox/FR-325`),
and production eviction is on for the gateway (`sandbox/FR-335`), the
platform SHALL at once stop running always-running sandboxes that have
served no request and changed no state for the production idle window
(24 hours by default, `:evict_production_idle_ms`, never shorter than the
eviction floor of `sandbox/FR-325`): the lowest plan first in the order of
`billing/FR-008`, and within a plan one never visited first and then the
least recently visited, one at a time until the start fits. A Free
account's production environment is on-demand (`tenancy/FR-012`) and so
goes with the previews, before any paid one. Production eviction SHALL
be on unless an operator turned it off, and SHALL leave the
environment's availability mode unchanged. A start SHALL never be
refused for want of memory while a candidate remains; when none
remains, it waits as `sandbox/FR-324` and `sandbox/FR-327` say. Under
requests for more always-running sites than the gateways hold, the sites
that fit SHALL stay up and the rest SHALL wait; no start SHALL stop a site
inside the floor to take its place.

#### Scenario: on by default, the lowest plan and the oldest visit first {#sandbox/FR-329/S1}
- **GIVEN** a full gateway with no operator choice, holding idle always-running sandboxes on Business visited 75 hours ago and on Pro visited 50 hours and 25 hours ago, and a Pro one visited 10 hours ago
- **WHEN** a start needs the memory of one sandbox, and later another
- **THEN** the Pro sandbox visited 50 hours ago is stopped first and the one visited 25 hours ago second
- **AND** the Business sandbox and the Pro one visited within the day keep running

#### Scenario: an active free user's start stops an idle paid app {#sandbox/FR-329/S2}
- **GIVEN** a full gateway holding a Pro production sandbox idle for 50 hours and two sandboxes visited a minute ago
- **WHEN** a Free account's sandbox starts there
- **THEN** the Pro sandbox is stopped and the Free sandbox is placed

#### Scenario: off, no production app is stopped {#sandbox/FR-329/S3}
- **GIVEN** production eviction turned off in the application environment, and a full gateway of idle always-running sandboxes
- **WHEN** a start needs memory
- **THEN** none of them is stopped and the start waits for room

#### Scenario: round-robin requests over more sites than fit make no carousel {#sandbox/FR-329/S4}
- **GIVEN** both idle windows set to 0, a gateway with room for three sandboxes, and five stopped always-running sites
- **WHEN** each site is requested in turn, four rounds over, through the cold-start and capacity-wait paths
- **THEN** at no point do more than three run, and no site is stopped within 5 minutes of its start or last request
- **AND** the evictions after the first round equal those of the first, the first three sites run at the end, and the other two are starting with a capacity wait queued

### Requirement: `sandbox/FR-336` — an evicted production app starts again once memory frees

Each gateway sampling round (every five minutes, `deployment/FR-035`), the
platform SHALL queue an owed start for every always-running sandbox whose
latest stop was an eviction and for which a gateway has room, the highest
plan first and within a plan the most recently visited first, counting the
room the earlier starts of the round take. One with no room SHALL stay
stopped until a later round or its next request (`sandbox/FR-334`). A
re-warm SHALL NOT need an eviction, and the start of an evicted sandbox
that finds no room SHALL stop no sandbox inside the eviction floor of
`sandbox/FR-325`.

#### Scenario: room frees, it starts again {#sandbox/FR-336/S1}
- **GIVEN** an evicted Pro production sandbox and a gateway with room for it
- **WHEN** the sampling round runs
- **THEN** an owed start is queued for its environment

#### Scenario: no room, it stays stopped {#sandbox/FR-336/S2}
- **GIVEN** an evicted production sandbox and a full gateway
- **WHEN** the sampling round runs
- **THEN** no start is queued

#### Scenario: a re-warm and a request stop nothing inside the floor {#sandbox/FR-336/S3}
- **GIVEN** both idle windows set to 0, an evicted production sandbox, and a gateway filled by sandboxes that have just started
- **WHEN** the sampling round runs, and then a visitor requests the evicted sandbox
- **THEN** no start is queued by the round, no sandbox is stopped, and the evicted sandbox is starting with a capacity wait queued
