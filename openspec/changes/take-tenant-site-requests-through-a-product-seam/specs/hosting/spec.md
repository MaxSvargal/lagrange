## ADDED Requirements

### Requirement: `routing/FR-064` - a tenant site's dynamic requests pass the platform's checks before the product's handler

A request to `/_site/` on a hostname of an environment with a site
handler SHALL be resolved to that environment by its `Host`. An unsafe
method SHALL be refused with 403 when its `Origin` is not one of the
environment's hostnames or its `Sec-Fetch-Site` is `cross-site`. A
request over the tenant's rate SHALL answer 429. A repeated
`Idempotency-Key` from the same environment SHALL receive the first
answer without calling the handler again. Any other request SHALL be
passed to the product's handler.

#### Scenario: the handler gets the right tenant {#routing/FR-064/S1}
- **GIVEN** environments A and B with hostnames `a.example.test` and `b.example.test`
- **WHEN** `GET /_site/list` reaches `b.example.test`
- **THEN** the handler is called once with B's handles

#### Scenario: a cross-site post is refused {#routing/FR-064/S2}
- **WHEN** `POST /_site/form` reaches `a.example.test` with `Origin: https://evil.example` or `Sec-Fetch-Site: cross-site`
- **THEN** the answer is 403 and the handler is not called

#### Scenario: a repeated key gets the first answer {#routing/FR-064/S3}
- **GIVEN** a post to A with `Idempotency-Key: k1` that answered 201
- **WHEN** the same post is sent again
- **THEN** the answer is the same 201 and body, and the handler was called once

#### Scenario: keys are per tenant {#routing/FR-064/S4}
- **GIVEN** the post of S3 to A
- **WHEN** B receives a post with `Idempotency-Key: k1`
- **THEN** B's handler is called

### Requirement: `routing/FR-065` - each tenant request is bounded in memory, time and concurrency

Each request SHALL run in its own process with a heap limit of 1,000,000
words and a timeout of 2 s by default. A request over either SHALL be
ended and answer 503, and the log SHALL name the tenant. A tenant SHALL
run at most 8 requests at once by default; a further request SHALL wait
up to 1 s for a slot and then answer 429 with `Retry-After`. Limits of
one tenant SHALL NOT delay another.

#### Scenario: a runaway request is ended alone {#routing/FR-065/S1}
- **WHEN** A's handler allocates past the heap limit, and another of A's requests runs at the same time
- **THEN** the first answers 503 and the log names A
- **AND** the second answers 200

#### Scenario: a busy tenant waits, then gets 429 {#routing/FR-065/S2}
- **GIVEN** A with 8 requests held open
- **WHEN** a ninth request to A and one request to B arrive
- **THEN** B answers at once
- **AND** A's ninth answers 429 with `Retry-After` after 1 s, or 200 if a slot freed within it

#### Scenario: a slow request times out {#routing/FR-065/S3}
- **WHEN** A's handler takes 3 s
- **THEN** the answer is 503 after 2 s

### Requirement: `routing/FR-066` - the handler gets handles scoped to one tenant, and the seam has a version and a contract suite

The handler SHALL receive a repo, a job inserter, a storage presigner
and a clock that reach only its environment. A handler SHALL declare
the seam version it targets with `version/0`; the seam SHALL serve the
current and the previous version, and a handler on another SHALL fail
the boot check naming both. The platform SHALL ship a contract suite a
product runs over its handler.

#### Scenario: another tenant is unreachable through each handle {#routing/FR-066/S1}
- **GIVEN** environments A and B, each with a row and an object
- **WHEN** A's handles read every row, insert a job, and presign B's object key
- **THEN** only A's row is read, the job lands in A's store, and the presigned URL is under A's prefix

#### Scenario: an old handler is named at boot {#routing/FR-066/S2}
- **GIVEN** the seam at version 3 and a handler whose `version/0` is 1
- **WHEN** the platform boots
- **THEN** the boot check fails naming version 1 and the served versions 2 and 3

#### Scenario: the suite passes a conforming handler and fails a leaking one {#routing/FR-066/S3}
- **WHEN** the suite runs over the fixture handler and over one that reads with the platform's own repo
- **THEN** the first passes and the second fails its isolation case
