## Why

`mix axonn.context.brief <Context>` prints what an agent needs before it
edits one context: layer, callees, exports, resources and actions,
requirement ids, the test command and the gate steps on its paths
(`verification/FR-047`). It lives in axonn's `ops/lib/context_brief.ex`
(316 lines) with axonn's paths hard-coded (`@tests "apps/axonn/test/axonn"`,
`@trees`). Reelsberry declares its contexts in `contexts.exs` and runs
gatehouse, but has no brief, so a new agent there starts by reading files.

Depends on: none.

## What Changes

- `mix gatehouse.brief <Context>` in gatehouse. It reads the contexts file,
  the app trees and the test roots from the `brief:` section of
  `.gatehouse.exs`, and the gate steps from the product's gate list.
- `--json` prints the same facts as one JSON object.
- axonn's `Ops.ContextBrief` becomes the `brief:` section plus an alias.

## Non-Goals

- New facts in the brief. It prints what FR-047 already lists.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-047` names `mix gatehouse.brief` and
  the `brief:` settings, and adds `--json`.

## Impact

`packages/gatehouse/lib/gatehouse/brief.ex`, one mix task, its tests and the
gatehouse usage rules.

## Consumers

- axonn: `use-the-shared-context-brief`.
- Reelsberry: `orient-a-new-agent`.

Cost: one task moved, not written. Escape hatch: a product without a
`brief:` section gets the declared context names and a message naming the
section.
