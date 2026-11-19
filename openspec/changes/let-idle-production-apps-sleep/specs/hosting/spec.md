## ADDED Requirements

### Requirement: `sandbox/FR-329` — a paid production environment sleeps when idle only when its owner chose it

A production environment on a paid account SHALL stay always-running unless a
member who may change the environment chose "sleep when idle" for it; with that
choice it SHALL be on-demand with an idle timeout of 3600 seconds, and withdrawing
the choice SHALL make it always-running again and start it if it is stopped. The
choice SHALL be recorded on the environment, and it SHALL have no effect on an
environment that is on-demand for its purpose or plan.

#### Scenario: a paid production environment stays up by default {#sandbox/FR-329/S1}
- **WHEN** a production environment on a Pro account is created with no choice made
- **THEN** its availability mode is always-running

#### Scenario: the owner's choice lets it sleep after an hour {#sandbox/FR-329/S2}
- **GIVEN** a running production environment on a Pro account
- **WHEN** its owner chooses sleep when idle
- **THEN** its availability mode is on-demand with an idle timeout of 3600 seconds
- **AND** the idle sweep stops it once no request has been observed for that long

#### Scenario: withdrawing the choice wakes it and keeps it up {#sandbox/FR-329/S3}
- **GIVEN** a production environment on a Pro account that sleeps by its owner's choice and is stopped
- **WHEN** its owner withdraws the choice
- **THEN** its availability mode is always-running
- **AND** a start of its sandbox is requested

#### Scenario: a stranger cannot make another account's app sleep {#sandbox/FR-329/S4}
- **WHEN** a member of another account sets sleep when idle on the environment
- **THEN** the change is refused and the environment is unchanged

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
