## Context

`Lagrange.Engine.Tenants.WithWork` read the trigger's action with `Ash.read!/1` and made
the tenants unique in Elixir. D5 of `2026-11-02-bound-the-platforms-hot-paths` chose that
because `DISTINCT ON` could hide a tenant behind `:stranded`'s `NoSandboxHeld`. The
query-count test could not see the cost, since one query can return any number of rows.

`NoSandboxHeld` is an `after_action` hook that drops a run whose attachment holds a
sandbox. The attachment sits behind the `Lagrange.Engine.Workspace` port, and
`Unhosted` has none, so the check cannot become part of the engine's SQL.

## Goals / Non-Goals

**Goals:** a listing's rows follow the tenants holding work, not the runs due.

**Non-Goals:** the proposal lists them.

## Decisions

**D1. A listing drops the read's `after_action` hooks and asks for distinct tenants.**
`Ash.Query.unset([:sort, :select, :after_action])`, then `Ash.Query.distinct(:tenant_id)`
and `Ash.Query.select(:tenant_id)`. The filter stays the trigger's own, so the read
remains the one definition of its work. `:select` goes too, because `NoSandboxHeld`'s
`ensure_selected` widens it to every column, which took `:stranded`'s sorted row from
32 bytes to 434 and its temp writes from 1,033 pages to 15,046.

A listing only has to be a superset, because the tenant's own pass judges every run. That
removes the objection D5 recorded rather than working around it: the sandbox check leaves
the listing and stays in the pass. A tenant whose stale runs all hold a sandbox costs one
empty pass, which every active tenant paid before D5.

Keeping the hook is rejected, and by a test. `Ash.Query.distinct/2` with the hook left on
drops a tenant whose kept row holds a sandbox, so its other stranded runs are never swept.
`engine/FR-548/S2` failed on that form with an empty listing, and `S1` passed on it, so
both scenarios are needed.

Composing the Ecto query from `Ash.data_layer_query!/2` is rejected too. It works, but the
`raw_ecto` source rule refuses it in `lib`, and an Ash spelling exists. The `run` closure
that call returns still applies `after_action`, so it does not help.

**D2. `DISTINCT ON`, chosen by measurement.** Runs seeded in a rolled-back transaction on
the test database, with `ANALYZE`, across 55 seeded tenants of which 5 hold work.

200,000 due runs and 200,000 live ones. The first two columns are `list_tenants/1` end to
end, and the last three are the query alone:

| Read | Before | Shipped, `DISTINCT ON` | Plain `DISTINCT` | `EXISTS` over active tenants | `LATERAL ... LIMIT 1` |
|---|---|---|---|---|---|
| `:lapsed_stages` | 200,005 structs, 1949 ms | 5 rows, 142 ms | 5 rows, 51 ms | 5 rows, 51 ms | 5 rows, 40 ms |
| `:stranded` | not run, one more read per row | 5 rows, 237 ms | 5 rows, 242 ms | 5 rows, 195 ms | 5 rows, 89 ms |
| `:abandoned` | not run | 0 rows, 51 ms | 0 rows, 49 ms | 0 rows, 32 ms | 0 rows, 3645 ms |

Plain `DISTINCT` hashes where `DISTINCT ON` sorts, so it is cheaper on `:lapsed_stages`,
but it needs raw Ecto. `EXISTS` is flattened into a hash semi join, so it scans as they do.
`LATERAL` stops early on the two run reads but rescans threads once per tenant on
`:abandoned`.

20,000 due runs, 20,000 live ones and 400,000 terminal ones:

| Read | Shipped | Plan |
|---|---|---|
| `:lapsed_stages` | 5 rows, 21 ms | bitmap scans of `engine_runs_stage_lease_held` and `engine_runs_live` |
| `:stranded` | 5 rows, 126 ms | bitmap scan of `engine_runs_live` |

**The index narrows the read and does not serve a distinct scan.** No plan above skips
between tenants. A partial index keeps terminal history out of the read, but the server
still visits each non-terminal candidate and sorts the matches. So rows fetched and client
memory follow tenants, while server time follows non-terminal runs. When half the table
matches, the planner prefers a sequential scan. `engine_runs_stage_lease` and
`engine_runs_stranded_sweep` were not chosen for these listings. No plan skips, so no new
index would change this and none is added.

## Risks / Trade-offs

- [Server time still grows with non-terminal runs] → About 240 ms per 200,000 on the
  slowest read, on one read per trigger per minute. A true skip needs a recursive query
  that cannot reuse the read's filter, which would give a sweep two definitions of its work.
- [The sort spills to disk at this size] → About 1,000 temp pages at 200,000 matches, on
  the test database's `work_mem`.
- [A later `after_action` on a trigger's read will not run in the listing] → That is the
  intent, since a listing is a superset. `WithWork`'s moduledoc says so.
- [An empty pass for a tenant whose stale runs all hold a sandbox] → It costs what a pass
  cost before D5, and it runs one attachment read per run, as noted in the proposal.
- [Measured on a development machine's test database] → Ratios and plans carry over better
  than the milliseconds. Production's row counts remain unmeasured.
