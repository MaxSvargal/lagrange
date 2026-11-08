## Context

`FlowSettings` is tenant-isolated and tenant-content. The purge reads it
by `[tenant_id, id]`. Its only index besides the primary key is the
unique `[tenant_id, flow, version]`, which a read by id does not use.

## Decisions

### D1. The index is declared on the resource

`postgres do custom_indexes do index([:tenant_id, :id]) end end` on
`FlowSettings`, as the billing resources declare theirs. `mix ash.codegen`
writes the migration and snapshot.

## Reuse record

- `custom_indexes` of `AshPostgres.DataLayer`.

## Enforcement

- A test reads `pg_indexes` for an index of `engine_flow_settings`
  keyed on `(tenant_id, id)` (`engine/FR-604/S1`).

## Risks / Trade-offs

- A new index on a small table adds a little write cost. Accepted.

## Open Questions

None.
