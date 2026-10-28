## Why

An organization can be offboarded and purged, but its owner cannot take
its data out first. The purge already knows every tenant table
(`Lagrange.Tenancy.Content`, `tenancy/FR-016`); an export that reads the
same source cannot miss a table the purge removes. The user chose both
triggers (2026-10-29): on the owner's request, and automatically before a
purge.

Depends on: `split-the-platform-package` (tenancy and storage settle),
`give-platform-sweeps-their-own-queue` (the export job's queue),
`add-the-extension-contract` (storage is an extension; export needs it),
`prepare-row-level-security` (export runs on the system repo).

## What Changes

- **`Lagrange.Tenancy.Export`** and `mix lagrange.tenant.export <id>`. It
  walks `Content.order(Content.resources())`, the purge's steps, and writes
  one archive: a JSONL file per resource, the organization's stored objects
  under `objects/`, and `manifest.json` (resources, row counts, object
  count, missing objects, schema version, started and finished times).
- **Export treatment is declared, never hand-listed.** `tenant_content`
  gains `export` (default: rows). `export false, reason: "..."` skips a
  resource with its reason in the manifest. Attributes Ash marks
  `sensitive?: true` (tokens, secrets, password hashes) are always left
  out; there is no option to include them.
- **Delivered by link.** The archive is written through `Lagrange.Storage`
  under the tenant's prefix. The owner gets an email with a signed link
  that expires in 24 hours and is scoped to that one archive. Each
  download writes an audit row (who, when, IP).
- **Trigger 1, on request.** `Lagrange.Tenancy.request_export/2` (an Ash
  action with a code interface) for the product's button. One export in
  flight per organization; at most one requested per 24 hours, refused
  with `:rate_limited` and the time of the next allowed request.
- **Trigger 2, before purge.** `offboard` queues the export. The purge's
  first pass snoozes while that export is in flight and runs once it has
  finished or its failure is recorded, within the existing window between
  `offboard` and the purge. An export that cannot finish does not block
  the purge past the window: the failure is recorded, operators are
  alerted, and the purge proceeds.
- **Large tenants.** Rows stream per resource in keyset batches; the job is
  an Oban job whose progress (resource, last key) is stored, so a retry
  resumes and a finished part is never rewritten.

## Non-Goals

- An import of the archive.
- Exports of a single user's data (a separate account-level request).
- The product's button and page; products wire them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tenancy`: adds `tenancy/FR-031` (an organization's data exports to one
  archive), `tenancy/FR-032` (the purge waits for the export) and
  `tenancy/FR-033` (every tenant resource declares its export treatment).

## Impact

`lagrange_resource` (the `export` option), `lagrange_platform` tenancy
(the export, the worker, the purge's wait), storage, the identity mailer,
a migration for export runs and download audit rows. Metric: tenant
resources without an export treatment (target 0, gated).

## Consumers

- axonn and Reelsberry: add the button where the owner manages the
  organization; declare `export false` with a reason where needed.

Cost: one worker, one Ash resource, one DSL option. Escape hatch: the
pre-purge export can be turned off per product
(`config :lagrange_platform, Lagrange.Tenancy.Export, before_purge: false`).

## Open questions

- Window length. The purge runs after `finalize_offboarding`; this change
  assumes the window before it is long enough for an export. Not verified
  that every product has a grace period before finalize; if not, the
  export runs at `finalize` on the system repo, before the purge's first
  pass.
- Archive retention after delivery (proposal: 7 days, then removed).
