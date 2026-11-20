## ADDED Requirements

### Requirement: `sandbox/FR-329` — a start short of memory stops idle production apps, the lowest plan first

When a sandbox start, a deploy's build included, still needs memory after
every idle on-demand sandbox in its reach is stopped (`sandbox/FR-325`),
and production eviction is on for the gateway (`sandbox/FR-335`), the
platform SHALL at once stop running always-running sandboxes that have
served no request and changed no state for the production idle window
(24 hours by default, `:evict_production_idle_ms`): the lowest plan first in the order of
`billing/FR-008`, and within a plan one never visited first and then the
least recently visited, one at a time until the start fits. A Free
account's production environment is on-demand (`tenancy/FR-012`) and so
goes with the previews, before any paid one. Production eviction SHALL
be on unless an operator turned it off, and SHALL leave the
environment's availability mode unchanged. A start SHALL never be
refused for want of memory while a candidate remains; when none
remains, it waits as `sandbox/FR-324` and `sandbox/FR-327` say.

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

### Requirement: `sandbox/FR-334` — an evicted production app stays stopped through recovery and wakes on its next request

Boot recovery SHALL NOT restart an always-running sandbox whose latest
stop was an eviction (`sandbox/FR-325`, `sandbox/FR-329`). Its next
request SHALL start it as a stopped always-running sandbox is started
today, and the eviction SHALL raise no stop notification to its owner.

#### Scenario: recovery leaves it stopped {#sandbox/FR-334/S1}
- **GIVEN** an always-running sandbox stopped by an eviction
- **WHEN** boot recovery runs
- **THEN** it recovers nothing, queues no start, and the sandbox stays stopped
- **AND** its stop's operation record reads "evicted" with the megabytes freed

#### Scenario: a request wakes it {#sandbox/FR-334/S2}
- **GIVEN** the sandbox of S1
- **WHEN** a request for its environment owes a start
- **THEN** the sandbox is running

### Requirement: `sandbox/FR-335` — an operator turns production eviction off and on per gateway, without a restart

An operator SHALL be able to turn production eviction off or on for a
gateway, or return it to the application default
(`LAGRANGE_EVICT_PRODUCTION_UNDER_PRESSURE`, on unless set to `false` or
`0`), and the next start SHALL follow the choice with no restart. Only
an operator SHALL make the choice. Turning it off SHALL NOT stop idle
on-demand sandboxes from being evicted.

#### Scenario: turned off on the gateway, the next start evicts no production app {#sandbox/FR-335/S1}
- **GIVEN** a full gateway of idle always-running sandboxes
- **WHEN** an operator turns production eviction off on that gateway, and a start needs memory
- **THEN** none of them is stopped
- **AND** once the operator returns the gateway to the default, the next such start stops the lowest-plan one

### Requirement: `sandbox/FR-336` — an evicted production app starts again once memory frees

Each gateway sampling round (every five minutes, `deployment/FR-035`), the
platform SHALL queue an owed start for every always-running sandbox whose
latest stop was an eviction and for which a gateway has room, the highest
plan first and within a plan the most recently visited first, counting the
room the earlier starts of the round take. One with no room SHALL stay
stopped until a later round or its next request (`sandbox/FR-334`).

#### Scenario: room frees, it starts again {#sandbox/FR-336/S1}
- **GIVEN** an evicted Pro production sandbox and a gateway with room for it
- **WHEN** the sampling round runs
- **THEN** an owed start is queued for its environment

#### Scenario: no room, it stays stopped {#sandbox/FR-336/S2}
- **GIVEN** an evicted production sandbox and a full gateway
- **WHEN** the sampling round runs
- **THEN** no start is queued

### Requirement: `sandbox/FR-330` — a site keeps a static snapshot of its public pages for when it sleeps

Before the idle sweep stops a sandbox whose application serves pages, the platform
SHALL capture what an anonymous visitor gets for the home page and the same-site
pages and assets it links to, within a configured byte bound, and keep it as that
environment's snapshot, replacing the previous one. A response SHALL be captured
only when it answered 200 to a request carrying no cookies or credentials, set no
cookie, and was not marked `no-store` or `private`. A failed or partial capture
SHALL NOT delay or prevent the stop, and a new deployment SHALL discard the
environment's snapshot.

#### Scenario: the sweep captures before it stops {#sandbox/FR-330/S1}
- **GIVEN** an on-demand sandbox whose home page links to `/about` and a stylesheet
- **WHEN** the idle sweep stops it
- **THEN** the environment's snapshot holds the home page, `/about` and the stylesheet as served

#### Scenario: a personal or uncacheable response is not kept {#sandbox/FR-330/S2}
- **WHEN** a page answers with a `Set-Cookie` header or `Cache-Control: private`
- **THEN** it is not in the snapshot

#### Scenario: a failed capture does not keep a sandbox up {#sandbox/FR-330/S3}
- **WHEN** the application does not answer the capture
- **THEN** the sandbox is stopped as it would have been
- **AND** the environment keeps no snapshot from that capture

#### Scenario: a deployment discards the old snapshot {#sandbox/FR-330/S4}
- **WHEN** a new deployment of the environment goes live
- **THEN** the environment has no snapshot until the next capture

### Requirement: `sandbox/FR-331` — a visitor of a sleeping site sees its snapshot at once while it wakes

A `GET` or `HEAD` request carrying no cookie or credentials, for a path the
sleeping environment's snapshot holds, SHALL be answered from the snapshot with
status 200 while the wake runs, marked to the visitor as a saved copy and never
stored by a shared cache. The snapshot page SHALL turn into the live page once the
site answers, and a form submitted on it SHALL be sent only once the live site
can take it. Any other request SHALL get today's answer.

#### Scenario: the home page comes back from the snapshot {#sandbox/FR-331/S1}
- **GIVEN** a stopped on-demand environment whose snapshot holds `/`
- **WHEN** an anonymous visitor requests `/`
- **THEN** the response is 200 with the snapshot's page, marked as a saved copy, with `Cache-Control: no-store`
- **AND** one start of the sandbox is requested

#### Scenario: a path the snapshot lacks gets the waiting page {#sandbox/FR-331/S2}
- **WHEN** an anonymous visitor requests a path the snapshot does not hold, or a visitor sends a cookie
- **THEN** the answer is the waiting page with `503` and `Retry-After`, as before

#### Scenario: the page becomes live without a reload by the visitor {#sandbox/FR-331/S3}
- **GIVEN** a visitor on a snapshot page
- **WHEN** the site starts answering
- **THEN** the page is replaced by the live page

#### Scenario: a form on the snapshot is held, not lost {#sandbox/FR-331/S4}
- **GIVEN** a visitor who filled in a form on a snapshot page
- **WHEN** they submit it before the site answers
- **THEN** nothing is sent to the sleeping site and the visitor is told it is waking
- **AND** the form is submitted with what they typed once the site answers

### Requirement: `sandbox/FR-332` — a wake holds the first requests briefly before answering "starting"

A request that wakes a site or arrives while it starts SHALL be held for at most a
configured time (8 seconds by default, 0 turns the hold off) while the start runs,
and SHALL then be answered with a redirect to the same address if the site answers
by then, or with the snapshot or the waiting page if it does not. A held request
SHALL NOT be forwarded to the sandbox, and the number held at once per environment
SHALL be bounded, a request over the bound being answered at once.

#### Scenario: a fast wake looks like a slow page, not an error {#sandbox/FR-332/S1}
- **GIVEN** a stopped on-demand environment whose start takes 3 seconds
- **WHEN** a request arrives for it
- **THEN** about 3 seconds later the answer is a `307` to the same address

#### Scenario: a slow wake falls back to the snapshot or the page {#sandbox/FR-332/S2}
- **GIVEN** a start that takes longer than the hold
- **WHEN** the hold ends
- **THEN** the request is answered from the snapshot, or with the waiting page when the snapshot does not hold it

#### Scenario: the hold is bounded {#sandbox/FR-332/S3}
- **WHEN** more requests arrive for one waking environment than the bound allows
- **THEN** each one over the bound is answered at once without waiting

### Requirement: `sandbox/FR-333` — every wake's duration is measured and reported

Each wake SHALL emit its duration from the first request that found the sandbox
not running to the application answering, with the environment, the cause of the
wake and whether the start waited for a slot or for memory. The host status SHALL
report the p50 and p95 of wake durations over the last 7 days.

#### Scenario: a wake emits its duration {#sandbox/FR-333/S1}
- **WHEN** a request wakes a stopped environment and its application then answers
- **THEN** one wake event is emitted with the time between the two, the environment and the cause

#### Scenario: the host status shows the wake percentiles {#sandbox/FR-333/S2}
- **GIVEN** recorded wakes of 2, 4, 6 and 30 seconds
- **WHEN** the host status is read
- **THEN** it reports the p50 and p95 of those wakes
