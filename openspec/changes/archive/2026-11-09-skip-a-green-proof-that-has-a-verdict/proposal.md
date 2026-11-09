## Why

Both loop accounts run a `lagrange-green.path` and service for the same mirror. They serialise on the mirror's lock, but the second account then proves the sha the first just failed: one failed push paid for two full prepush runs.

## What Changes

- After taking the lock, `lagrange-green` exits 0 without proving when `lagrange-green-failed` already names the sha it would prove. A `green` that equals or descends from the sha already skipped; a newer sha is still proved.

## Non-Goals

- Retrying a failed sha automatically: a person removes the marker or pushes a new commit.

## Impact

- `packages/lagrange_host`: `priv/ansible/roles/loop_host/files/lagrange-green` and `test/loop_host_prepush_test.exs`.
- Capability: `deployment`.

## Consumers

- The prepush accounts' `lagrange-green.service` units: a failed push is proved once.
  Cost: a failed sha is not retried by the service while its marker stands.
  Escape hatch: delete `lagrange-green-failed` and push again.
