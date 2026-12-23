## ADDED Requirements

### Requirement: `deployment/FR-1496` - a green landing of main deploys the product

A product whose `.gatehouse.exs` sets `land: [deploy: [host: ALIAS]]` SHALL
be deployed to ALIAS when its mirror on the CI host receives a `main` head
whose tree has a recorded green prepush. The mirror's `post-receive` hook
SHALL only write a deploy request and return. A unit of the loop account
SHALL run `mix host.deploy --host ALIAS` for that sha in the product's
checkout, one deploy at a time per product, a newer request superseding a
queued one. Each request SHALL end in one verdict row, `deployed`, `failed`
(naming the step and the log's last lines) or `skipped` (naming the
reason), and one message on the operator's notice channel. A head with no
recorded green prepush SHALL NOT be deployed.

A product whose `.gatehouse.exs` sets `land: [deploy: [staging: "SCRIPT"]]`
SHALL instead run SCRIPT in the clone at each landed `main` head, with no
green prepush asked, on the host that serves its staging; a host that serves
none SHALL end the request in a `skipped` row (owner, 2026-12-23: staging
ships every landing without checks).

#### Scenario: a green main is deployed {#deployment/FR-1496/S1}
- **GIVEN** a product with `land: [deploy: [host: "prod"]]` and a fake `mix host.deploy` that records its argv
- **WHEN** its mirror receives a `main` head whose tree has a recorded green prepush
- **THEN** the hook returns before the deploy runs, the deploy runs once with `--host prod` at that sha, and the verdict stream gains one `deployed` row with the sha

#### Scenario: a head with no green prepush is not deployed {#deployment/FR-1496/S2}
- **GIVEN** the same product
- **WHEN** its mirror receives a `main` head whose tree has no recorded green prepush
- **THEN** no deploy runs and the verdict stream gains one `skipped` row naming the missing prepush

#### Scenario: a landing on a staging product ships with no checks {#deployment/FR-1496/S3}
- **GIVEN** a product with `land: [deploy: [staging: "ship.sh"]]` on a host that serves staging
- **WHEN** its mirror receives a `main` head with no recorded green prepush
- **THEN** `ship.sh` runs once at that sha and the verdict stream gains one `deployed` row, or a `failed` row when the script fails
