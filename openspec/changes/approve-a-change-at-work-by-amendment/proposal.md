## Why

Three changes of 2026-11-06 were implemented while their contracts sat in
`proposed/` and their status read `in-progress`: `prepare-a-worktree-once-
per-lock` (7 of 7 tasks ticked), `stop-a-push-that-breaks-a-product` (5 of
5), and `version-the-public-surface`, whose proposed amendment adds
`platform/FR-156` and an SCR on `FR-101`. The approve task refuses all
three with "is in-progress; only a draft is approved", so the only way
to put the contract in place was to flip the status back to `draft`, which
rewrites the history of the work. A survey of the tree the same day found
five more changes with a ticked task and only a proposed contract
(`close-the-tenant-gaps-of-durable-listeners`, `declare-the-public-surface-
in-one-place`, `keep-the-package-suites-honest`, `pay-down-the-ratchet-
rows` and `tell-a-caller-when-its-signal-missed-the-run`). Nothing stops a
lane from ticking a task before its contract is approved, so the gap
recurs silently.

## What Changes

- **The approve task accepts an `in-progress` change that holds a proposed
  contract.** The proposed file becomes the change's `contract.yaml`
  (replacing the one it has: an amendment), or becomes it when the change
  has none and a task is already ticked (retroactive). The status is not
  touched. The commit's `Approval-Kind:` trailer names `amendment` or
  `retroactive`. Every other check and refusal applies unchanged: the
  status check, `openspec validate --strict`, the proposed-contract check,
  the orchestrator's refusals and the actor rules.
- **A new check refuses a ticked task in a change with no `contract.yaml`.**
  `mix gatehouse.openspec.check` fails, naming the change, the first ticked
  task and the way out. A change that sets `skip_specs: true` is exempt.

## Non-Goals

- Approving without a person or the orchestrator. The actor rules of
  `verification/FR-1008` are unchanged: an agent never approves.
- Judging whether an amendment is a good one. The approver reads the diff
  of `contract.yaml`; the task only moves the file.
- Flipping a status to get past either check.
- Changing how a draft is approved. A draft's commit carries no
  `Approval-Kind:` trailer.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: two requirements are added, `verification/FR-1108` (a
  change at work is approved by its proposed contract) and
  `verification/FR-1109` (a ticked task needs an approved contract).

## Impact

- `Gatehouse.OpenSpec.Approve`, `mix gatehouse.openspec.approve`, the new
  `Gatehouse.OpenSpec.TickedWithoutContract` and its step in
  `mix openspec.check`.
- Until the changes listed above are approved, the new check fails on
  them; that is the check doing its work, and one approve run clears it.
