## Why

`docs/agents/codemap.md` is hand-kept: 46 lines in Lagrange, 100 in axonn,
where it changed in 77 commits. Its package and context rows restate what
`mix.exs`, `ash_domains` and each `@moduledoc` first line already say, and
drift until someone notices. `brief-a-context-from-gatehouse` already reads
the same facts per context.

Depends on: `brief-a-context-from-gatehouse`.

## What Changes

- `mix gatehouse.codemap --write` writes a generated region of the codemap:
  one row per package or context with its path, its layer and its
  moduledoc's first sentence.
- `mix gatehouse.codemap --check` reports a stale region in `precommit`.
- Prose outside the region stays hand-written.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-301`, the codemap's package and context table
  is generated and checked.

## Impact

One gatehouse task, one precommit step.

## Consumers

- axonn: `generate-the-codemap` switches its table.
- Reelsberry: gains a codemap from the task.

Cost: one task. Escape hatch: prose outside the region.
