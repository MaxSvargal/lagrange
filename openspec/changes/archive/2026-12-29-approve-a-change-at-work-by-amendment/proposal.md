## Why

Three changes of 2026-11-06 were implemented while their contracts sat in
`proposed/` and their status read `in-progress`: `prepare-a-worktree-once-
per-lock` (7 of 7 tasks ticked), `stop-a-push-that-breaks-a-product` (5 of
5), and `version-the-public-surface`, whose proposed amendment adds
`platform/FR-156` and an SCR on `FR-101`. The approve task refused all
three with "is in-progress; only a draft is approved". A survey of the
tree the same day found five more changes with a ticked task and only a
proposed contract (`close-the-tenant-gaps-of-durable-listeners`,
`declare-the-public-surface-in-one-place`, `keep-the-package-suites-
honest`, `pay-down-the-ratchet-rows` and `tell-a-caller-when-its-signal-
missed-the-run`). Nothing stops a lane from ticking a task before its
contract is approved, so the gap recurs silently.

The route for the change at work already exists:
`remove-the-places-agents-get-stuck` (task 3.3, `verification/FR-1103`)
adds `mix gatehouse.openspec.approve CHANGE --reapprove`, which approves
an `in-progress` change and leaves its status. This change adds only the
check that keeps the gap from reopening. An earlier draft of this change
also built the route; it was dropped so that one implementation remains.

## What Changes

- **A new check refuses a ticked task in a change with no `contract.yaml`.**
  `mix openspec.check` fails, naming the change, the first ticked task
  and the way out: the approve task, with `--reapprove` for a change that
  is `in-progress`. A change that sets `skip_specs: true` is exempt.

## Non-Goals

- Any change to how a change is approved. `--reapprove` and the actor
  rules of `verification/FR-1008` are as they are.
- Flipping a status to get past the check.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: one requirement is added, `verification/FR-1142` (a
  ticked task needs an approved contract).

## Impact

- The new `Gatehouse.OpenSpec.TickedWithoutContract` and its step in
  `mix openspec.check`.
- Until the contracts of the changes listed above are approved, the check
  fails on them; that is the check doing its work, and one `--reapprove`
  run per change clears it.
