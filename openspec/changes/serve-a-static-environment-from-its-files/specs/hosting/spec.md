## ADDED Requirements

### Requirement: `sandbox/FR-1568` - a files artifact deploys, promotes and rolls back with no sandbox

An artifact SHALL have a kind, `:release` or `:files`, `:release` when
unset. A `:files` artifact SHALL be the file set of one workspace commit
and SHALL be immutable. Deploying it, promoting it and rolling back to
it SHALL pin it to the environment and SHALL NOT start, wake or keep a
sandbox.

#### Scenario: publishing a static site starts no sandbox {#sandbox/FR-1568/S1}
- **GIVEN** an environment with no sandbox
- **WHEN** a `:files` artifact is deployed to it
- **THEN** the environment pins the artifact
- **AND** no sandbox is provisioned, started or woken

#### Scenario: promotion serves the same bytes {#sandbox/FR-1568/S2}
- **GIVEN** a development environment pinned to a `:files` artifact
- **WHEN** it is promoted to production
- **THEN** production pins the same artifact, and each file it serves is byte-identical to development's

#### Scenario: rollback re-pins the previous files {#sandbox/FR-1568/S3}
- **GIVEN** an environment deployed with `:files` artifacts A then B
- **WHEN** it is rolled back
- **THEN** it serves A's files, and no sandbox is started

### Requirement: `routing/FR-063` - a static environment is served from its files at the edge

The edge SHALL route each hostname of an environment pinned to a `:files`
artifact to a file root named for the environment, whether or not a
sandbox exists, and SHALL NOT pass such a request to the catch-all that
starts sandboxes. A deploy SHALL switch the root in one step. A missing
path SHALL answer 404 with the site's `404.html` when it has one. A path
whose name carries a content hash SHALL be sent with `Cache-Control:
public, max-age=31536000, immutable`; any other path SHALL be sent with
`Cache-Control: no-cache`.

#### Scenario: a static site answers with no sandbox {#routing/FR-063/S1}
- **GIVEN** a static environment with no sandbox
- **WHEN** a request reaches its hostname for `/`
- **THEN** the site's `index.html` is served
- **AND** no sandbox start is requested

#### Scenario: a deploy never serves a mix of two artifacts {#routing/FR-063/S2}
- **GIVEN** a static environment serving artifact A
- **WHEN** artifact B is deployed while its pages are requested
- **THEN** every response is A's file or B's file, and no request answers 404 for a path both hold

#### Scenario: a missing page is the site's not-found page {#routing/FR-063/S3}
- **GIVEN** a static site whose files include `404.html`
- **WHEN** a request names a path it has no file for
- **THEN** the response is 404 with that page's body

#### Scenario: hashed assets are cached and pages are not {#routing/FR-063/S4}
- **WHEN** `/assets/app-3f9a1c2b.css` and `/index.html` are requested
- **THEN** the first carries `Cache-Control: public, max-age=31536000, immutable`
- **AND** the second carries `Cache-Control: no-cache`
