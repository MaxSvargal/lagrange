## Context

`StoreSnapshots.restore/2` overwrites a whole store from a dump after a
`:pre_restore` capture. That is right for an operator's disaster
recovery. It is wrong for a product's undo, which must keep the platform
tables of the store and report what the undo threw away.

## D1. Rewind

`rewind(snapshot_id, tables: [name], credential: c, hold: ref)`:

1. Refuse unless `ref` is held (D2), the row is `:completed` and the file
   matches its size and SHA-256.
2. Capture the live store (`:pre_restore`), as `restore/2` does.
3. `pg_restore` the snapshot into a scratch database `<db>_rewind_<id>`
   on the same server, under the same role.
4. For each table, compare scratch and live by primary key with
   `IS DISTINCT FROM` over `row_to_json`. A key only live is `:insert`, a
   key in both with different values is `:update`, a key only in scratch
   is `:delete`.
5. In one transaction on the live store: `TRUNCATE` the tables, then copy
   the rows back from scratch through `dblink`, or through
   `COPY ... TO STDOUT` / `COPY ... FROM STDIN` from the release when
   `dblink` is missing.
6. Drop the scratch database whatever happened, and return
   `{:ok, %{changes: [%{table, op, key, before, after}], previous: row}}`.

A table without a primary key is refused before step 3.

## D2. Write hold

`Lagrange.Hosting.WriteHold` is an Ash resource keyed by
`environment_ref`, with `held_by`, `reason` and `expires_at`
(default 10 minutes).

- `hold/2` inserts the row; a second hold answers `{:error, :held}`.
- `release/1` deletes it.
- `held?/1` reads it through a cache of 1 second per node.

A product's write path asks `held?/1` and answers 503 with
`Retry-After`. An expired row counts as released, so a crashed rewind
never holds writes forever.

## D3. Outside the caller's transaction

`rewind/2` refuses with `{:error, :in_transaction}` when the platform
repo is inside a transaction. The caller holds, rewinds, records the
changes in its own transaction, then releases.

## Forward review

### Related changes

- Axonn `undo-a-site-change-through-the-platform-rewind`: the first
  caller.
- Axonn `change-a-managed-sites-schema`, D7: the behaviour this replaces.

### Options

Two-way door: `restore/2` is unchanged and `rewind/2` is new, so a
revert removes only the new path. Rejected:

- Tracking changes with triggers on every table. That costs every write
  and misses rows written before the trigger existed.
- Diffing by `updated_at`. Deletes leave no row to read.

### Load and time budget

One scratch restore per undo: the dump's restore time, the same as
today's restore, plus one pass per table. Undo is a rare owner action.

### Complexity

Linear in the rows of the named tables.

### Resource bounds

The scratch database needs the store's size again on the same server,
for the length of the rewind. The rewind refuses when free space is
below twice the dump's size.

### Recursion and re-entry

The hold refuses a second rewind of the environment. Its expiry ends an
abandoned one.

### Failure and degraded mode

Any failure before step 5 commits leaves the live store untouched and
drops the scratch database. A failure in step 5 rolls back its
transaction. The `:pre_restore` capture stays for the operator.

### Security and tenancy

The scratch database is created under the store's own role on its own
server. Nothing crosses tenants. The returned rows go only to the
caller.

A member cannot hold, read or release a write hold. `test/access.matrix`
pins those refusals so that the derived examples skip them.

### Public interface

`StoreSnapshots.rewind/2` and `Lagrange.Hosting.WriteHold`.

### Observability

A log line per rewind with the counts per table and op. Telemetry
`[:lagrange, :hosting, :rewind, :stop]`.

### Second and third step

Generated products undo their own migrations through the same call.
