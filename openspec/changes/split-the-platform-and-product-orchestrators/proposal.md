## Why

One orchestrator drives the platform and every product, so its context carries three codebases and the owner cannot tell whose decision a log row is. A platform fix and a product feature compete for one merge queue. The owner decided on 2026-11-08 to have two kinds of orchestrator.

## What Changes

- **The Lagrange orchestrator owns the platform:** its loops, the host roles and `host.converge`, the canary, Lagrange `main` and the stable tags (`pin-products-to-a-stable-release-tag`).
- **Each product orchestrator owns its product:** its changes, its loops and its merge queue. It reaches Lagrange only through an intake branch (`take-product-proposals-through-intake-branches`) and never writes to Lagrange `main`.
- **One decision log with a `repo` column.** Both kinds append to the same `decisions.tsv`, one row per decision, naming the repo. Each orchestrator keeps its own merge queue.
- **The hand-off waits for green loops.** Product orchestrators take over only once the platform's loops are green; until then the Lagrange orchestrator drives them.

## Non-Goals

- Running both in one session. They are separate sessions and the loop database is the shared record (`hand-the-orchestrator-to-a-fresh-session`).
- Merging the queues. A product's merge never waits on Lagrange's queue.
- A new permission model. The existing `claude_plugin` settings of each repo apply.

## Impact

- The orchestrator skill (`lagrange-orchestrator`): a role switch by repo, and the decision log header gains `repo`.
- `mix lagrange.loop decisions` reads and appends the column.
- Capability: `coding-loop`.

## Consumers

- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md` and the decision log reader.
  Cost: one more column on every row, filled from the checkout.
  Escape hatch: a row with an empty `repo` reads as the Lagrange repo, so older rows stay valid.
- RESHER, Axonn and Reelsberry orchestrators.
  Cost: they stop touching Lagrange directly.
  Escape hatch: the owner can still push to Lagrange by hand, and the decision log records it.
