## ADDED Requirements

### Requirement: `sandbox/FR-347` — a re-warm starts only a recently visited site

The sampling round of `sandbox/FR-336` SHALL queue an owed start for an
evicted always-running sandbox only when the sandbox had a request within
the re-warm window, 24 hours by default. Any other evicted sandbox SHALL
stay stopped until its next request.

#### Scenario: a visited site starts again {#sandbox/FR-347/S1}
- **GIVEN** an evicted production sandbox last requested an hour ago and a gateway with room for it
- **WHEN** the sampling round runs
- **THEN** an owed start is queued for its environment

#### Scenario: an unvisited site stays asleep {#sandbox/FR-347/S2}
- **GIVEN** an evicted production sandbox last requested two days ago and a gateway with room for it
- **WHEN** the sampling round runs
- **THEN** no start is queued, and its next request starts it

### Requirement: `sandbox/FR-348` — a held request is answered by the waking application

A request to a waking sandbox that the snapshot does not answer SHALL be held
while the sandbox starts, up to 25 s for a request whose `Accept` does not
name `text/html` and up to the configured hold for one that does. Once the
sandbox answers, the platform SHALL forward the held request to it with its
method, headers and body, and SHALL answer the sender with the application's
own status, headers and body. A request still held at its bound SHALL get
`503` with `Retry-After`.

#### Scenario: a webhook wakes the site and gets its answer {#sandbox/FR-348/S1}
- **GIVEN** a stopped on-demand sandbox whose application answers `POST /hooks/pay` with `201`
- **WHEN** a sender without cookies posts a JSON body to `/hooks/pay`
- **THEN** the sender gets `201` from the application after its start, no redirect, and the application received the body unchanged

#### Scenario: a start past the bound gets 503 {#sandbox/FR-348/S2}
- **GIVEN** a stopped sandbox whose start takes longer than the bound
- **WHEN** a webhook is posted to it
- **THEN** the sender gets `503` with `Retry-After` at the bound, and the start goes on

### Requirement: `sandbox/FR-349` — the wake fits the webhook bound

The platform SHALL measure each wake from the first request to the
application's first answer, and the p95 wake of a Phoenix sandbox on the
production host SHALL stay under the 25 s bound of `sandbox/FR-348`.

#### Scenario: the measured wake is reported against the bound {#sandbox/FR-349/S1}
- **GIVEN** wakes recorded over the last 7 days
- **WHEN** the host status is read
- **THEN** it reports the wake p50 and p95 and whether the p95 is under 25 s
