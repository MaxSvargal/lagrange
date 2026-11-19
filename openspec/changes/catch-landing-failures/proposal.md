## Why

Landing the sandbox refit fix (Lagrange `5b8ad9c48`, Axonn pin bump on
2026-11-19) hit five failures that no check caught where they started:

- **Sandboxes stopped starting after a release and nothing said so.** On
  the Axonn host the one gateway held 9216 MB reserved against a 4600 MB
  total, so every start waited, and `lagrange-status`
  (`packages/lagrange_host/priv/ansible/roles/platform/files/lagrange-status:146`)
  printed the gateway unit `active`. The operator learned it from a person's
  "The sandbox could not be started".
- **The capacity wait and the placement disagreed on the amount.** A
  waiting start was re-checked against its cap (1536 MB) while the
  placement reserves the refitted amount (256 MB)
  (`packages/lagrange_hosting/lib/lagrange/hosting/workers/await_capacity.ex:1`), so starts that fit
  waited until the hold ran out.
- **Axonn pinned a Lagrange commit that `main` did not hold.** The pin
  pointed at `fix/payment-decline-reason-on-bagi`; its tests were red
  under `main`'s guards, and the landing found it only when the merge
  ran `mix prepush` hours later.
- **A pass recorded in a lane worktree did not count in the main
  checkout.** `mix prepush` passed on the exact commit in
  `lagrange-wt/refit-placements`, and the push from the main checkout was
  refused with "prepush has no recorded pass": the ledger is per checkout
  (`packages/gatehouse/lib/gatehouse/gates.ex:1242`).
- **A worktree without built assets turned the gate red.** Axonn's
  `prepush` in a fresh worktree failed the admin passkey journey because
  `apps/axonn_admin/priv/static/assets` was never built; the preflight
  (`packages/gatehouse/lib/gatehouse/preflight.ex:84`) checks
  `node_modules` but not built assets, so 46 minutes of lanes ran first.

## What Changes

- `lagrange-status` and `mix host.status` report a sandbox capacity
  item: it fails when an available gateway's reserved memory exceeds its
  total, and warns when a start has waited past the hold.
- The capacity wait checks room for what the placement would reserve,
  not for the sandbox's cap (already built in `5b8ad9c48`; this change
  gives it a requirement and a scenario).
- `mix lagrange.upgrade` warns, and a product's `prepush` fails, when the
  pinned Lagrange ref is not reachable from the framework's `main`.
- `mix gatehouse.passed` accepts a pass recorded for the same commit and
  tree in another worktree of the same repository.
- The gate preflight builds an app's missing or stale static assets (and
  installs a missing `node_modules`) before the first step, and stops the
  gate only when that repair fails.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: `sandbox/FR-320`, the capacity wait uses the reservation.
- `deployment`: `deployment/FR-429`, the host status names over-reserved
  gateways and long waits.
- `platform`: `platform/FR-277`, a product's framework pin is on the
  framework's `main`.
- `gates`: `testing/FR-1411`, a pass is shared between worktrees of one
  repository; `testing/FR-1412`, the preflight builds missing assets.

## Non-Goals

- Queueing `:no_capacity` starts with a message to the person; a separate
  change.
- Reconciling the gateway total (4600 MB `memory.high`) with the host's
  memory.
- Changing what the push guard of `close-the-push-guard-and-worktree-gaps`
  checks.

## Impact

- `packages/lagrange_host`: the `lagrange-status` reader, the
  `product-sandbox-launch` tool (a `capacity` subcommand) and
  `LagrangeHost.Report`.
- `packages/lagrange_hosting`: a capacity reading of the gateways and the
  waiting starts, which the release's `rpc` answers.
- `packages/lagrange_gen`: `mix lagrange.upgrade` and a pin check.
- `packages/gatehouse`: `Gatehouse.Gates.ledger/2` readers and
  `Gatehouse.Preflight`.

## Consumers

- Axonn: `apps/axonn/lib/axonn/release.ex` runs the release the capacity
  item reads through `product-sandbox-launch`, and Axonn's `mix.exs` and
  `mix.lock` hold the pin the `framework_pin` step reads.
  Cost: one release-tool subcommand, one status item, one gate step.
  Escape hatch: drop `framework_pin` from `.gatehouse.exs`; a release
  without the subcommand gets a `warn` item.
- Reelsberry: pins Lagrange in its `mix.lock` and runs the same host
  status; gets both checks with the next pin bump and converge.
  Cost: none beyond the pin bump. Escape hatch: as Axonn's.
