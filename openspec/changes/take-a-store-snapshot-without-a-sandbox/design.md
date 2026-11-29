## D1. A nil sandbox, the store from the credential

The row keeps `store` (the database the capture read) and
`environment_ref`; those are what a restore compares before it writes.
`sandbox_ref` stays as the credential lookup key when present. No new
attribute and no new option: `restore/2` already takes `credential:` for
a store the platform holds no sandbox row for.

## D2. A restore with nothing to look up refuses

When the row's `sandbox_ref` is nil and neither `into:` nor `credential:`
is given, `restore/2` returns `{:error, {:no_credential, id}}` before the
`:pre_restore` capture, so nothing is written.
