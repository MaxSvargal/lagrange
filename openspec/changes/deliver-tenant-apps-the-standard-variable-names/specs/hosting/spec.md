## ADDED Requirements

### Requirement: `sandbox/FR-1574` - an environment gets the standard Phoenix names

Every environment SHALL receive `DATABASE_URL`, `SECRET_KEY_BASE`,
`PHX_HOST`, `PORT` and, when the platform has a collector,
`OTEL_EXPORTER_OTLP_ENDPOINT`. The `LAGRANGE_DB_*`, `AXONN_DB_*`,
`LAGRANGE_SECRET_KEY_BASE` and `AXONN_SECRET_KEY_BASE` names SHALL be
written only for an application whose `config/runtime.exs` reads one
of them.

#### Scenario: a new application sees only standard names {#sandbox/FR-1574/S1}
- **GIVEN** an application whose `runtime.exs` reads `DATABASE_URL` and `SECRET_KEY_BASE`, and a database secret containing `@`
- **WHEN** its environment file is written
- **THEN** it holds `DATABASE_URL` that connects to its database, `SECRET_KEY_BASE`, `PHX_HOST` and `PORT`
- **AND** no name starting `LAGRANGE_DB_`, `AXONN_DB_`, `LAGRANGE_SECRET` or `AXONN_SECRET`

#### Scenario: an application on old names keeps booting {#sandbox/FR-1574/S2}
- **GIVEN** an application whose `runtime.exs` reads `LAGRANGE_DB_HOST`
- **WHEN** its environment file is written
- **THEN** it holds the old database names and the standard ones, with the same values

### Requirement: `sandbox/FR-1575` - a project with an object store gets the standard S3 names

An environment of a project with an object store SHALL receive
`AWS_ENDPOINT_URL_S3`, `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`,
`AWS_REGION` and `S3_BUCKET`, with keys that reach only that project's
bucket or prefix.

#### Scenario: the S3 names reach the project's own store {#sandbox/FR-1575/S1}
- **GIVEN** projects A and B with object stores
- **WHEN** A's environment file is written and A's keys list B's prefix
- **THEN** the file holds the five names, and the listing is refused

#### Scenario: a project without a store gets no S3 names {#sandbox/FR-1575/S2}
- **WHEN** the file of a project with no object store is written
- **THEN** it holds no `AWS_` name and no `S3_BUCKET`

### Requirement: `sandbox/FR-1576` - the AI gateway is delivered under the OpenAI names

The AI token's deliverables SHALL be `OPENAI_BASE_URL`, the gateway URL
followed by `/v1`, and `OPENAI_API_KEY`, the project's gateway token.
`LAGRANGE_AI_*` and `AXONN_AI_*` SHALL be written only for an
application whose `runtime.exs` reads one of them.

#### Scenario: an OpenAI client reaches the gateway {#sandbox/FR-1576/S1}
- **GIVEN** the gateway at `https://gw.example.test`
- **WHEN** a project's deliverables are read
- **THEN** `OPENAI_BASE_URL` is `https://gw.example.test/v1` and `OPENAI_API_KEY` is the project's token
- **AND** no `LAGRANGE_AI_` or `AXONN_AI_` name is among them

#### Scenario: an application on old AI names keeps them {#sandbox/FR-1576/S2}
- **GIVEN** an application whose `runtime.exs` reads `LAGRANGE_AI_TOKEN`
- **WHEN** its deliverables are read
- **THEN** they hold the OpenAI names and `LAGRANGE_AI_TOKEN`, `LAGRANGE_AI_GATEWAY`
