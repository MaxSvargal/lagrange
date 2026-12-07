## Why

Owner, 2026-12-06 (translated): "Yes, I accept all the proposals and
specs, implement them." And 2026-12-07: "Yes, take them all. Some already
have specs; update them and take them into work." This is one of the
proposals so accepted; the lane `lg-contrast-1206` that was to draft it never
ran.

Tasks written as "Unverified: needs a live run" stayed open for weeks,
because a lane cannot reach production
(`packages/lagrange_host/lib/mix/tasks/host.logs.ex:22` reaches a host only
through its inventory) and the person has no reason to look.
On 2026-12-06 the orchestrator closed them in minutes with read-only SQL on
production. Read on that day, for `state-favicon-admin-and-legibility-rules`
task 1.2 (Axonn): `/private/tmp/claude-501/orch/int/q22.sql` counts the
latest project plans since 2026-11-18 that carry an `owner_area`
declaration, `q24.sql` compares that with whether the brief asked for an
admin area, `q26.sql` lists the plan text around each declaration. The
answer sat in three queries; the task waited for someone to think of them.

## What Changes

- **A task names a live check (`coding-loop/FR-2119`).** A task line may
  carry `Live-check: <product>/<name>`. The check is defined in the
  product, at `openspec/live-checks/<name>.exs`, as a read-only SQL query
  and a pass rule over its single result row. `mix openspec.check` refuses
  a `Live-check:` whose definition does not exist, whose SQL writes
  (anything but one `SELECT` or `WITH ... SELECT`), or whose rule names a
  column the query does not return.
- **A scheduled job runs each named check read-only
  (`coding-loop/FR-2120`).** For each unticked task naming a check, on the
  loop host, `mix lagrange.loop live_checks` runs the query on the
  product's production host through its host inventory and `mix host.*`
  (a new `mix host.query`: the host runs `psql` in a read-only transaction
  as its own role). The job never holds the secrets, and a host that
  cannot be reached records `unreachable` and tries again next tick. It
  records the result, the time and the commit in the change
  (`live-checks.tsv`).
- **A result opens an item, never a tick (`coding-loop/FR-2121`).** A pass
  opens an inbox item keyed `live-check:<change>:<task>` reading "tick with
  this evidence" with the row. A fail opens a fix item with the row and the
  rule. The job never ticks a task and never edits `tasks.md`.

## Non-Goals

- Writing production data, or any query that is not one read-only
  statement.
- Ticking a task by itself: a person or the orchestrator ticks it from the
  item.
- A check of a host the inventory does not name, or a secret in the query's
  text.
- Defining the Axonn checks here: they follow (task 4.1).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2119`, `coding-loop/FR-2120`,
  `coding-loop/FR-2121`.

## Open changes matched

Searched `openspec/changes` for `Live-check`, "live check" and "Unverified":
two design notes that say "Unverified" about a model-call behaviour
(`accelerate-the-build-agent`, `hold-a-loop-through-a-sign-in-loss`), not a
task marker. Considered as models for the job and its timer:
`catch-dependency-drift-on-main-each-night` (approved, not edited): its
nightly tick and the item-only-when-red pattern are reused. No draft matched.

## Impact

- `packages/gatehouse_openspec`: the marker and its check in
  `mix openspec.check`.
- `packages/lagrange_loop`: `Lagrange.Loop.LiveChecks.tick/2`,
  `mix lagrange.loop live_checks`.
- `packages/lagrange_host`: `mix host.query`.

## Consumers

- Lagrange's own changes: `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex`
  reads the marker, and any Lagrange task can name a check.
  Cost: one definition file per check.
  Escape hatch: leave the marker off a task.
- Axonn: its `state-favicon-admin-and-legibility-rules` 1.2 closes from
  evidence at the next tick after the pin bump (task 4.1). Reelsberry and
  any product with a host inventory: the same.
  Cost: one definition file per check, and a host the inventory names.
  Escape hatch: the same.

## Metric

`live_check_tasks_open_over_a_day`: unticked tasks whose text says a live run
is needed and that stay open past a day. Several, weeks old, on 2026-12-06;
target 0 for those with a check.

## Evidence

Dated 2026-12-06 (orchestrator) and 2026-12-07 (Lagrange `server/main`
92362cdaa6).

| What | Where |
|---|---|
| Tasks left open for weeks with "needs a live run" | orchestrator's read, 2026-12-06 |
| Closed in minutes by read-only SQL | `/private/tmp/claude-501/orch/int/q22.sql`, `q24.sql`, `q26.sql` |
| Host commands read over ssh through the inventory | `packages/lagrange_host/lib/mix/tasks/host.logs.ex` (`Inventory.resolve`) |
| A nightly tick that opens items by key | `catch-dependency-drift-on-main-each-night`, `Inbox.open/2` |
| Task markers parsed by one reader | `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex` |

## Open Questions

1. Pass rule form: a list of `{column, op, value}` triples on one row is
   assumed; a rule over several rows is out of scope.
2. The Axonn definitions' home: `openspec/live-checks/` in the product is
   assumed.
