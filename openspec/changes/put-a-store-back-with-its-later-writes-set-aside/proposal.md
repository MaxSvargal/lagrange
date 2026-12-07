## Why

Axonn undoes a managed site's schema change
(`Axonn.Hosting.Sites.undo/3`, Axonn `sites/FR-060`) with its own
code: a write hold, a scan for rows written since the snapshot, and a
whole-store restore. The architectural review of 2026-12-07 found four
problems:

- The scan reads only `inserted_at`. Since sites gained `update` and
  `delete` actions, rows changed or deleted after the snapshot are lost
  without a trace.
- `StoreSnapshots.restore/2`
  (`packages/lagrange_hosting/lib/lagrange/hosting/store_snapshots.ex:143`)
  replaces the whole store, so the job queue
  and the idempotency keys are rewound with it. Mail already sent can
  then be sent again.
- The write hold lives in one node's memory, so other nodes keep
  writing.
- The restore runs inside the product's transaction on the platform
  database.

None of this is specific to sites. Any product that undoes a migration
of a tenant's store needs the same mechanism. The owner decided on
2026-12-07 that it goes to the platform now (generic means platform).

## What Changes

- `StoreSnapshots.rewind/2` puts chosen tables of a store back to a
  snapshot. It restores the snapshot into a scratch database, diffs each
  table by primary key against the live store, and replaces only those
  tables in one transaction. It returns every row that was inserted,
  updated or deleted since the snapshot, with its values before and
  after. Tables not named stay as they are.
- `Lagrange.Hosting.WriteHold` holds an environment's writes on every
  node through a row on the platform database. A second rewind of a held
  environment is refused.
- The rewind runs outside any caller transaction. The caller records
  the returned changes after it succeeds.

## Consumers

- Axonn: `Axonn.Hosting.Sites.undo/3` (`undo-a-site-change-through-the-platform-rewind`).
- Generated products undoing their own store migrations.

## Non-Goals

- Point-in-time recovery from WAL.
- Merging the changed rows back automatically. The product decides what
  to show its owner.

## Capabilities

### Modified Capabilities

- `hosting`: the rewind of chosen tables and the cluster-wide write
  hold.

## Impact

`packages/lagrange_hosting`: `store_snapshots.ex`, `data_store/dump.ex`
(restore into a named database), a new `write_hold.ex` resource and
migration. Axonn's `undo-a-site-change-through-the-platform-rewind`
takes it.

## Open Questions

- Decided 2026-12-07 (owner, "yes" to fixing both review parts now):
  drafted and run at once.
