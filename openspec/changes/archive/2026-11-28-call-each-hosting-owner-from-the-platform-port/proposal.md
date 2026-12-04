## Why

The engine reaches hosting through `Lagrange.Hosting.PlatformPort`. Nine of its callbacks take two hops to reach the module that does the work:

- `execute_in_sandbox/3` delegates to `Lagrange.Hosting` (`packages/lagrange_hosting/lib/lagrange/hosting/platform_port.ex:39`), which delegates to `Lagrange.Hosting.Interface` (`packages/lagrange_hosting/lib/lagrange/hosting/sandbox.ex:232`);
- the holder callbacks call `Hosting.reserve/attach/attachment/record_sandbox/record_start/record_restore/detach/backfill_attachments` (`packages/lagrange_hosting/lib/lagrange/hosting/platform_port.ex:45-84`), each a `defdelegate` to `Lagrange.Hosting.Attachments` (`packages/lagrange_hosting/lib/lagrange/hosting/sandbox.ex:267-277`).

`Lagrange.Hosting.reconcile_sandboxes/1` also delegates to `Interface.reconcile_sandboxes/1` (`packages/lagrange_hosting/lib/lagrange/hosting/sandbox.ex:235`), which only calls `Lagrange.Hosting.Reconcile` (`packages/lagrange_hosting/lib/lagrange/hosting/interface.ex:124-127`).

A reader following a sandbox command from the engine opens three files to find one function. `decide_host/2` and `destroy_sandbox/1` already name their owners.

## What Changes

- `PlatformPort` names `Lagrange.Hosting.Interface` for `execute_in_sandbox/3` and `Lagrange.Hosting.Attachments` for the holder callbacks.
- `Lagrange.Hosting.reconcile_sandboxes/1` delegates to `Lagrange.Hosting.Reconcile`, and `Interface.reconcile_sandboxes/1` goes.
- The `Lagrange.Hosting` delegates stay: a product calls them (Axonn calls `sandbox_for_environment`, `provision_sandbox` and `execute_in_sandbox`).

## Non-Goals

- Removing a `Lagrange.Hosting` delegate that no in-repo code calls. Each is part of the domain's public surface for a product.
- `PlatformPort.restart_preview/2` and the materialized-app split, owned by `keep-the-core-compact`.

## Impact

- `packages/lagrange_hosting/lib/lagrange/hosting/platform_port.ex`, `sandbox.ex`, `interface.ex`.

## Consumers

- RESHER: takes hosting through `config/config.exs`; nothing it calls changes.
  Cost: none, no call change.
  Escape hatch: none needed.
- Axonn: calls the `Lagrange.Hosting` delegates, which stay with the same targets' behaviour.
  Cost: none.
  Escape hatch: none needed.
