## Why

Axonn's `change-a-managed-sites-schema` (task 0.2) captures and restores
the store of a managed site's environment before a schema change. Such an
environment has a store and no sandbox. `Lagrange.Hosting.StoreSnapshots`
cannot take it (`packages/lagrange_hosting/lib/lagrange/hosting/store_snapshots.ex:39`): `capture/1`'s subject requires `:sandbox_ref`, the
`StoreSnapshot.sandbox_ref` attribute is `allow_nil?: false`, and
`restore/2` looks the credential up by the row's sandbox. A caller would
have to invent a sandbox ref to write the row, and a restore of that row
would fail on the credential lookup.

Consumer: Axonn `change-a-managed-sites-schema`, task 0.2.

## What Changes

- `StoreSnapshot.sandbox_ref` may be nil; a migration drops the NOT NULL.
- `capture/1`'s subject takes `:sandbox_ref` as optional; the credential
  it already carries names the store.
- `restore/2` of a row with no sandbox needs `credential:` (or `into:`);
  without one it returns `{:error, {:no_credential, snapshot_id}}` and
  writes nothing, as it does today for any unrestorable row.

## Impact

`packages/lagrange_hosting/lib/lagrange/hosting/store_snapshot.ex`,
`store_snapshots.ex`, one migration, and their tests. Rows with a sandbox
behave as before.
