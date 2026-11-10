## Why

Axonn's VetinOS BUG-090 (board `axonn/yura`): three design revisions on
2026-11-05 each ran to their 30-minute ceiling. The host had no memory room
for a browser sandbox, and `Placements.admit/2` waited for room up to the
configured `:admission_wait_ms`, 15 minutes, for every caller alike. The
revision's before screenshots held its producer's start for 15 minutes, and
the designer's `render` call, which a person was waiting on, then waited
until the ceiling ended the lane. No caller could ask for a shorter wait.

## What Changes

- `Placements.admit/3` takes `wait_ms:`, the longest this call waits for
  room, over the `:admission_wait_ms` setting. `admit/2` waits as before.
- `BrowserSandbox.open/2` takes `:admission_wait_ms` and calls the admission
  module's `admit(mechanism, sandbox, wait_ms: ms)`; without it the module's
  `admit/2` is called as before.
- `Render.Browser` passes `:admission_wait_ms` through, never past what is
  left of its own 90-second budget.

The requirement is `sandbox/FR-310`, added to the `hosting` capability. It
extends Axonn's `sandbox/FR-283`, which Axonn's change
`settle-revisions-that-stall` modifies where Axonn's sandbox spec lives.

## Non-Goals

- No change to the configured wait, the browser's 3,072 MB reservation, or
  any caller that names no wait (the template recorder, capture).
- No bound on MCP tool calls in `Lagrange.Engine.Mcp`; killing a call mid-run
  would leave its sandbox behind.

## Impact

- `packages/lagrange_hosting/lib/lagrange/hosting/beam/placements.ex`
- `packages/lagrange_browser/lib/lagrange_browser/browser_sandbox.ex`
- `packages/lagrange_browser/lib/lagrange_browser/render/browser.ex`
- Capability: `hosting` (browser admission).

## Consumers

- Products that render designs (Axonn): pass `:admission_wait_ms` where a
  person waits. Cost: none for a caller that does not. An admission module
  other than `Placements` needs `admit/3` only if a caller names a wait.
