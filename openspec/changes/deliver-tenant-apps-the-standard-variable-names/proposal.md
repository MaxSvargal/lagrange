## Why

Axonn's draft `host-tenant-apps-on-standard-names` (task 0.1, its D5,
`axonn@f3157eb6e:openspec/changes/host-tenant-apps-on-standard-names/tasks.md:3`)
makes a generated application a plain Phoenix application that reads
only the names every Phoenix, S3 and OpenAI client already reads, so an
export runs anywhere unchanged. The platform delivers
`LAGRANGE_DB_*`, `LAGRANGE_SECRET_KEY_BASE`, `LAGRANGE_AI_GATEWAY`,
`LAGRANGE_AI_TOKEN` and their `AXONN_*` twins today, and no S3 or
OpenTelemetry names at all, so every generated `runtime.exs` carries
platform-specific reads.

The gateway half of that task is done: the approved
`serve-the-gateway-on-the-openai-protocol` serves `/v1/chat/completions`
and `/v1/embeddings` at `<gateway_url>/v1` (lane
`close-the-gateway-descriptor-gaps`, commit 4855c7cd58). This change is
the names half only.

## What Changes

- **Phoenix names (`sandbox/FR-1574`).** `Credentials` and
  `MaterializedApp` deliver `DATABASE_URL`, `SECRET_KEY_BASE`,
  `PHX_HOST`, `PORT` and `OTEL_EXPORTER_OTLP_ENDPOINT` to every
  environment.
- **S3 names (`sandbox/FR-1575`).** A project with an object store gets
  `AWS_ENDPOINT_URL_S3`, `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`,
  `AWS_REGION` and `S3_BUCKET`, scoped to its own bucket or prefix.
- **OpenAI names (`sandbox/FR-1576`).** `AiToken.deliverables/1` emits
  `OPENAI_BASE_URL` (the gateway URL with `/v1`) and `OPENAI_API_KEY`
  (the project's gateway token).
- **Old names only where read.** The old names are written only for an
  application whose `config/runtime.exs` still reads them (the check
  `Credentials.reads_credential?/1` already makes for the database), so
  a new application sees standard names only and a deployed one keeps
  booting.

## Non-Goals

- The gateway's OpenAI endpoints: `serve-the-gateway-on-the-openai-protocol`.
- Rewriting a deployed application's `runtime.exs`: Axonn's generator.
- The HMAC label inside `secret_key_base/1`:
  `rename-the-tenant-secret-salt-by-dual-read`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: `sandbox/FR-1574`, `sandbox/FR-1575`, `sandbox/FR-1576`.

## Consumers

- Axonn: its generator writes `apps/axonn_sites/priv/templates/app/runtime.exs.eex` on the standard names
  (`host-tenant-apps-on-standard-names` 2.1).
- Reelsberry: none today.

Cost: name lists in three modules and one source check.
Escape hatch: the old names stay for any application that reads them.

## Impact

- `lagrange_hosting`: `Credentials` (env text), `MaterializedApp` (slot
  boot reads `SECRET_KEY_BASE` first), `AiToken.deliverables/1`, the
  object-store delivery.

## Evidence

Read on Lagrange 46282fbd4c and Axonn `deploy-axonn-with-the-framework-scripts`, 2026-12-03.

| What | Where |
|---|---|
| Axonn task 0.1 and D5 | `axonn@f3157eb6e:openspec/changes/host-tenant-apps-on-standard-names/tasks.md:3`, `axonn@f3157eb6e:openspec/changes/host-tenant-apps-on-standard-names/design.md:77` |
| Database and secret names today | `packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:276` to `:287` |
| `PHX_HOST` already delivered | `packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:142` |
| Slot boot reads the old secret names | `packages/lagrange_hosting/lib/lagrange/hosting/materialized_app.ex:335` |
| AI names today | `packages/lagrange_hosting/lib/lagrange/hosting/ai_token.ex:51` to `:75` |
| The source check for old names | `packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:188` |
| No S3 or OTEL names delivered | `git grep -n "AWS_\|S3_BUCKET\|OTEL_EXPORTER" -- packages/lagrange_hosting/lib` finds none |
| Gateway OpenAI routes done | approved `serve-the-gateway-on-the-openai-protocol`, commit 4855c7cd58 |
