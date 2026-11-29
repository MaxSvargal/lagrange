# SCR-001: the price table of design D10 lives in `.gatehouse.exs`, which a lane may not edit

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

Recommended: the owner applies the patch below to `.gatehouse.exs`; the code reads it as is.

## Trigger

Signature: blocked write
Criterion: task 3.1 of `record-agent-work-in-one-event-shape`, design D10

## Current text

> `.gatehouse.exs` holds `prices:` (USD per million tokens per model and kind) and `prices_as_of:`

## Why the loop cannot satisfy it

`.gatehouse.exs` is read-only for a lane. Task 3.1 added `prices:`, `prices_as_of:`, `events:` and `sessions:` to the schema of `Gatehouse.Config`, and `Gatehouse.OpenSpec.Sessions.ingest/2` reads the table, but no row is set, so every `agent_usage` event carries `usd: null` until the table is written.

## Fault layer

Config

## Proposed replacement

Add before `extensions:`:

```elixir
  # USD per million tokens, the provider's list prices for the first-party
  # API; a cache write is the 5-minute write, 1.25 times input.
  prices_as_of: "2026-10-06",
  prices: %{
    "claude-opus-5-5" => %{input: 4.0, cache_write: 5.0, cache_read: 0.2, output: 20.0},
    "claude-sonnet-5-5" => %{input: 2.0, cache_write: 2.5, cache_read: 0.2, output: 10.0}
  },
```

As a patch:

```diff
--- a/.gatehouse.exs
+++ b/.gatehouse.exs
@@
   ],
+  prices_as_of: "2026-10-06",
+  prices: %{
+    "claude-opus-5-5" => %{input: 4.0, cache_write: 5.0, cache_read: 0.2, output: 20.0},
+    "claude-sonnet-5-5" => %{input: 2.0, cache_write: 2.5, cache_read: 0.2, output: 10.0}
+  },
   extensions: [Gatehouse.OpenSpec],
```

The two models are the ones the transcripts of 2026-11-06 name (13,526 and 2,561 assistant lines). A model with no row stays `usd: null` and is shown as a lower bound (`verification/FR-1132`).

## Behavior change?

**NO**

Events written before the table carry `usd: null`; the next ingest prices only new messages.

## Blast radius

contained
Capabilities affected: coding-loop

## Alternatives considered

- Price from `lagrange_model_access`. Rejected by design D10: `gatehouse` must not depend on it.
- A table file under `ops/`. Rejected: D10 names `.gatehouse.exs`, and one config file keeps one place to look.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept; .gatehouse.exs on main still holds no prices: row, so every agent_usage event is usd: null. The edit is a person's, outside this change, so it is task 3.3 with person/001-write-the-price-table.md carrying the table; the prices are to be checked against the list on the day, and the approved declare-gatehouse-settings-in-one-schema moves the keys under openspec: by gates/FR-041.
