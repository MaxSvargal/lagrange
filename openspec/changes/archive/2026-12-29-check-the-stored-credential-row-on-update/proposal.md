## Why

`verification/FR-013` requires a missing row on a tenant-isolated resource
to be answered as another tenant's row is, so the answer tells nobody
whether a row exists. `Lagrange.ModelAccess.Credential` breaks it: its one
policy, `expr(tenant_ref == ^context(:tenant_id))`
(`packages/lagrange_model_access/lib/lagrange/model_access/credential.ex:48`),
is checked in memory on the row the caller passes, so an update of a row
that is not stored answers `:not_found` (StaleRecord) while another
tenant's row answers `:forbidden`.

The derived matrix found it once the kit could draw the encrypted
`secret` (lane fix-1201k, 2026-12-01): `revoke`, `rotate` and `expire` fail
their `missing_row` cells; `revoke` and `expire` already failed on main.
Those three cells are skipped with a reason naming this change until it
lands.

## What Changes

- Credential's update actions authorize against the stored row, so a row
  that is not stored, or is stored under another tenant, is refused the
  same way, `:forbidden`.
- The three skipped `missing_row` cells run again and pass; the skip
  entries go.

## Consumers

- Lagrange: `packages/lagrange_model_access/lib/lagrange/model_access/credential.ex`.
- RESHER: none.

Cost: one read of the stored row per update of a credential.
Escape hatch: none needed; the refusal is the same for both cases.

## Impact

Credential updates no longer tell a caller whether another tenant's
credential id exists. Only `lagrange_model_access` changes.
