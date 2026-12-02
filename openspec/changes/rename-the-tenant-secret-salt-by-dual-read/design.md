## Context

`Credentials.fetch/1` reads the newest `SandboxCredential` row of a
sandbox; `secret_key_base/1` derives the key from that row's secret and
database under a fixed label. A reissued credential has a new secret,
so its key already changes on reissue.

Reuse record: the `hosting_credentials` table and its resource, the
existing derivation, the `old_names` `persisted:` row. New: one
attribute and its backfill.

## Decisions

### D1 Record the label per credential

`secret_label`, a string, not null after the backfill. New rows default
to `secret_key_base `; the migration sets the old label on every row
that exists. Alternative: a boolean `legacy_label?` (rejected: a second
rename would need another flag).

### D2 Move on reissue, not by a sweep

Axonn's D2 asks to re-derive every live secret in one transaction per
tenant "so no tenant's credentials change". A different label yields a
different key, so a re-derivation changes it and logs every visitor
out. The dual read keeps each key until the credential is reissued.

### D3 Alternative kept for the open question: store the key

Store each application's key encrypted beside its credential, backfill
it from the old derivation, and drop the HMAC. It removes the label
from the code at once, and adds a stored secret.

## Risks

- A tenant whose credential is never reissued keeps the old label; the
  baseline row stays until none does, and a count of rows per label
  tells when.

## Open questions

1. **When does an existing tenant move to the new label?** Options:
   (a) at its next credential reissue (no visitor logged out); (b) a
   sweep now, logging out every visitor of every tenant site once; (c)
   store each key encrypted (D3) and drop the derivation. Recommendation:
   (a), since no person using a tenant site loses a session. This
   touches tenant secrets, so the owner confirms before approval.
