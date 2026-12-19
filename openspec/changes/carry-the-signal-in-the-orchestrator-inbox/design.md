## Decisions

- **Severity is a calculation, not a column.** A regular expression over the key in the store gives every item, the backlog included, its severity with no migration or backfill, and `--critical` filters in the query. The classes live in one pattern, `Lagrange.Loop.Store.Item.critical/0`.
- **Repeats are counted in two columns**, `seen` and `last_seen_at`, through an atomic `:seen` update, so the health pass counts all its repeats in one statement; the item's `data` stays as it was, so a repeat wakes no `inbox --wait`. An expired item is marked in the column `closed_as`; a map attribute cannot take an atomic update.
- **Expiry rides the health pass**, one count and one atomic update over the open items, read through the partial index of open items; no new index.
- **Delegation is a repository key of the estate**, `person_delegate: [to: :orchestrator, grant: N]`, read through `Gatehouse.Estate.locate/1` when the orchestrator acts; the person's items keep their addressee, so withdrawing the setting returns them to the person.
- **The MCP server takes the default host entry, else the first**, and treats a target whose host part is this machine, `localhost` or `127.0.0.1` as local.

## Coordination

Lane lgflow-1219 raises the flow floors as one `alert` item keyed `stall:REPO`; this change marks `stall:` critical and adds no floor. The watch's own idle item becomes `stall:idle`, so the two never share a key.

## Forward review

### Related changes

`keep-the-inbox-to-decisions` keeps the inbox to decisions and folds asks (`coding-loop/FR-313`); this change adds counting, severity and expiry to the items that stay. Lane lgflow-1219's steward stall alert (`stall:REPO`) is the flow floor this change marks critical.

### Options

Two-way door: each requirement reverts alone. A `severity` column set by every caller (rejected: about forty callers and a backfill of the open backlog); counters in `data` (rejected: a map attribute takes no atomic update, so a pass would write each item); a separate expiry timer (rejected: the health pass already runs on every loop host).

### Load and time budget

One bulk update per health pass for the repeats, one count and one bulk update for the expiry, one estate read per orchestrator decision or inbox listing, one SSH round trip per MCP tool call.

### Complexity

One migration of three columns, one calculation, three actions on `Item`; no process, table or timer.

### Resource bounds

The expiry and the repeat count touch open items only, read through the partial index of open items; the severity is computed per row read and never stored.

### Recursion and re-entry

An expired wait that still holds is opened again by the next watch tick; the MCP's remote command runs the command line, not the MCP server, so it cannot route again.

### Failure and degraded mode

An unreadable estate reads as no delegation; an unreachable host fails the tool with its reason; a failed bulk update raises in the health pass as any store failure does.

### Security and tenancy

Delegation is opt-in per repository in the estate and names its grant in every decision; SSH runs with `BatchMode=yes` and the person's own keys; arguments are shell-quoted.

### Public interface

`inbox --critical`, the estate key `person_delegate`, the item fields `severity`, `seen`, `last_seen_at` and `closed_as`.

### Observability

`seen` and `last_seen_at` show how often an alert repeats; `decided_by` names a delegated decision and its grant; `closed_as` names an expired item.

### Second and third step

Set `person_delegate` on 178's estate (grant 13); move the remaining per-run alert keys (`harness:delivery:RUN`, `session:waiting:ID`) to one item per class when the next count shows them.
