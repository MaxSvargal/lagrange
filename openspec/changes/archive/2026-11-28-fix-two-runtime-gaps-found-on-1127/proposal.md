## Why

Two runtime defects were found in a review of 2026-11-27.

- A lost gateway can leave its sandboxes released and never restarted (`sandbox/FR-281`). `ReleaseOnLoss` (`packages/lagrange_hosting/lib/lagrange/hosting/beam/gateway/changes/release_on_loss.ex`) releases the placements and queues the restarts in `after_transaction`, after `mark_unavailable` has committed, and matches `{:ok, _job} = RestartSandbox.restart(id)`. If the queue insert fails, the release has already happened, the match raises, and the remaining sandboxes in the loop get no restart. Nothing retries, because the gateway is already `:unavailable`.
- A data-store connection leaks when its caller dies. `Connection.start_connection/1` (`packages/lagrange_hosting/lib/lagrange/hosting/data_store/connection.ex:106-140`) spawns an unlinked owner that traps exits and waits only for `:close`. If the caller crashes or is killed before `close/1`, the owner and its Postgrex backend live until the node stops.

## What Changes

- `ReleaseOnLoss` releases the placements and inserts the restart jobs in `after_action`, inside the `mark_unavailable` transaction, so both commit together or neither does. A failed insert is returned as the action's error, and the gateway stays as it was for the next heartbeat check to mark again.
- The owner process monitors its caller and closes the connection when the caller goes down, as it does on `:close`.

## Non-Goals

- `RegisterPaymentWebhook`'s unique states, which leave out `:executing`. A trigger during a run must queue a fresh run, so the gap looks deliberate.
- `Lagrange.Webhooks.Signature.key/1` raising on a malformed secret. The platform generates every endpoint secret (`Signature.generate/0`), and `verify/4` is test-only (`packages/lagrange_kernel/surface.baseline`).
- Moving the data-store callers to one `with_connection/2` form.

## Impact

- `packages/lagrange_hosting`: `beam/gateway/changes/release_on_loss.ex`, `data_store/connection.ex` and new tests.
- No resource attribute, action or policy changes: `mark_unavailable` keeps its arguments and its result.

## Consumers

- Axonn: `apps/axonn/mix.exs` takes `lagrange_hosting`; its sandboxes on a lost gateway are restarted or kept placed, never dropped between the two.
  Cost: none, no call change.
  Escape hatch: none needed.
- Reelsberry: `mix.exs` takes `lagrange_hosting`, as above.
  Cost: none.
  Escape hatch: none needed.
