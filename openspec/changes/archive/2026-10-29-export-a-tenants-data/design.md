## Decisions

- **The purge's steps are the export's steps.** A new tenant table is a
  purge step or the build fails (`PurgeCoversEveryTenantTableTest`, held in
  `content_declared_test.exs`); with the same source, it is exported too.
- **Sensitive by Ash, not by list.** `Ash.Resource.Info.attributes/1`
  with `sensitive?` drives the exclusion, so a new secret attribute is
  excluded once it is marked sensitive, which Ash already requires for
  logging redaction.
- **Rows, not actions.** Export reads via the system repo per resource,
  since read actions may filter rows the owner still owns (archived,
  soft-deleted).
- **One archive, streamed.** A zip written part by part to storage, so
  memory stays flat; resume restarts at the last completed part.

## Edge cases

| case | handling |
|---|---|
| secrets, tokens, password hashes | `sensitive?` attributes dropped always |
| very large tenant | keyset batches; resumable, idempotent job (unique per tenant and run) |
| stored object missing | logged; the manifest lists it under `missing_objects`; the export finishes |
| owner gone | link to the remaining admins; none, to the operators' address |
| link leak | 24-hour expiry, one archive, audit row per download |
| concurrent purge | the purge's first pass snoozes while an export is in flight; a requested export after `offboard` joins the pre-purge one |
| second request while one runs | refused, naming the in-flight export |

## Reuse record

- `Lagrange.Tenancy.Content`, `Lagrange.Storage`, Oban `snooze`,
  the identity mailer, Ash `sensitive?`.

## Enforcement

Tests keyed `tenancy/FR-031/S1`-`S5`, `tenancy/FR-032/S1`-`S2`,
`tenancy/FR-033/S1`.

## Risks / Trade-offs

- **The archive is the organization's whole data in one object.**
  Mitigation: tenant-prefixed storage, short link, audit rows, retention.
- **Export slows the purge.** Mitigation: bounded by the window.
