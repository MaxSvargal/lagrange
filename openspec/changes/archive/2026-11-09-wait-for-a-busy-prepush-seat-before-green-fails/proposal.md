## Why

When every seat of the prepush account is busy, for example with a hand-started proof of an older sha, `lagrange-prepush` refuses the start, `lagrange-green` writes `lagrange-green-failed` and exits, and the service marks the sha done. The push's proof is lost until the next push.

## What Changes

- `lagrange-green`, on a start refused because every seat is busy, waits for a running prepush of the account with `lagrange-prepush --wait`, then starts again from the mirror's current `main` tip. Any other refusal fails as before.

## Non-Goals

- Changing how `lagrange-prepush` assigns seats or words its refusal.

## Impact

- `packages/lagrange_host`: `priv/ansible/roles/loop_host/files/lagrange-green` and `test/loop_host_prepush_test.exs`.
- Capability: `deployment`.

## Consumers

- The prepush account's `lagrange-green.service`: a busy host delays the proof instead of losing it.
  Cost: the service waits as long as the running proof, at most 20 waits.
  Escape hatch: `lagrange-prepush --cancel SHORTSHA` the running proof.
