## Decisions

- **Severity is a calculation, not a column.** A regular expression over the key in the store gives every item, the backlog included, its severity with no migration or backfill, and `--critical` filters in the query. The classes live in one pattern, `Lagrange.Loop.Store.Item.critical/0`.
- **Repeats are counted in two columns**, `seen` and `last_seen_at`, through an atomic `:seen` update, so the health pass counts all its repeats in one statement; the item's `data` stays as it was, so a repeat wakes no `inbox --wait`. An expired item is marked in the column `closed_as`; a map attribute cannot take an atomic update.
- **Expiry rides the health pass**, one count and one atomic update over the open items, read through the partial index of open items; no new index.
- **Delegation is a repository key of the estate**, `person_delegate: [to: :orchestrator, grant: N]`, read through `Gatehouse.Estate.locate/1` when the orchestrator acts; the person's items keep their addressee, so withdrawing the setting returns them to the person.
- **The MCP server takes the default host entry, else the first**, and treats a target whose host part is this machine, `localhost` or `127.0.0.1` as local.

## Coordination

Lane lgflow-1219 raises the flow floors as one `alert` item keyed `stall:REPO`; this change marks `stall:` critical and adds no floor. The watch's own idle item becomes `stall:idle`, so the two never share a key.
