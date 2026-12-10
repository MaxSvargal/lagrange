## Why

The owner asked on 2026-12-10 (translated from Russian): "Maybe we should make the platform commands support batching?"

Today `mix lagrange.loop hold`, `unhold`, `priority`, `claim` and `release` each take one change (`coding-loop/FR-429`, `coding-loop/FR-055`, `coding-loop/FR-241`, `coding-loop/FR-391`). Each call is one mix boot on the loop host and, for the first three, one commit in the loop repository. On 2026-12-10 the orchestrator's 12 holds took over 10 minutes, and calls run side by side failed on the checkout's `index.lock`. At base `39113bdf38` the task matches one change per call (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:320`, `["priority", change, value]`, and the `hold`, `unhold`, `claim` and `release` clauses after it), and `Lagrange.Loop.FileHold.hold/4` commits one file (`packages/lagrange_loop/lib/lagrange/loop/file_hold.ex:77`). See design.md, `## Evidence`.

## What Changes

- **`coding-loop/FR-2254`: `hold`, `unhold` and `priority` take several changes in one call: one boot, one commit naming each change in a `Change:` trailer, one output line per change, and an all-or-nothing check before anything is written.** `priority` takes `CHANGE=N|none` pairs; `priority CHANGE N` keeps working.
- **`coding-loop/FR-2255`: `claim` and `release` take several changes in one call: one boot, one read of the live claims, one output line per change, and nothing pushed when one change is held by another or conflicts.**
- The single-change form is the batch form with one change; its output, refusals and commit stay as they are.
- The MCP tools `hold`, `unhold`, `priority`, `claim` and `release` pass their `args` to the command, so they take the list with no schema change; their descriptions come from the usage lines, which now show `CHANGE...`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-2254, coding-loop/FR-2255 (added).

## Non-Goals

- No batch form for `pause --change`, `resume --change` or `approve` (`approve` already takes several).
- Claims stay one ref per change on the claims remote: a batch pushes one ref per change, not one atomic push.

## Metric

- Wall time of holding 12 changes from the orchestrator: over 10 minutes on 2026-12-10; target one call under 1 minute.
- `index.lock` refusals of `hold` in the orchestrator's acts: target 0.

## Impact

- `lagrange_loop`: `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`, `Lagrange.Loop.FileHold`, `Lagrange.Loop.Priority`, `Lagrange.Loop.Steer`, `Lagrange.Loop.Claims`, `Lagrange.Loop.Commands`.
- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/tools.md`: the orchestrator's tool table.
- `packages/lagrange_loop/test/lagrange/loop/batch_steer_test.exs`: the tests of this change.
