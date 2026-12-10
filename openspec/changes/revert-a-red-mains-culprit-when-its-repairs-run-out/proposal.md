## Why

On 2026-12-04 the owner set the rule that checks run asynchronously and
nobody blocks on a wait (translated: "we can optimize checks better and not
slow processes down, running them asynchronously and not stopping work on
waits at all"), and answered "Yes!" (translated) to reverting a red main
automatically. A landing now proves itself after it reaches `main`; the
approved `start-a-repair-run-on-a-red-main` regrades a red head and opens
bounded repair runs (`coding-loop/FR-919`, `coding-loop/FR-920`), and when
the attempts are spent it leaves an item for the orchestrator. Until someone
answers, `main` stays red and every lane built on it inherits the red: on
2026-12-03 main stood red at `f462d58437` for hours while its fix waited in
a batch.
The loop reads a red main in `packages/lagrange_loop/lib/lagrange/loop/health.ex:207`.

## What Changes

- **`coding-loop/FR-2010`: spent repairs revert the culprit.** When the
  repairs of a red head are spent (`coding-loop/FR-920`) and the culprit
  search of `eject-a-landings-culprit-by-its-failing-tests` names exactly one
  landing, the steward pushes one revert of that landing's commits onto
  `main` through the train queue's hotfix path, and reopens the landing's
  change with the failing tests and the revert commit in a new task. With no
  single culprit it reverts nothing and the orchestrator item stays.
- **`coding-loop/FR-2011`: a revert is bounded and recorded.** One revert per
  red head; a revert whose own verdict is red is not reverted again and
  raises the orchestrator item. Each revert writes one decision row naming
  the head, the culprit, the failing tests and the revert commit.

## Non-Goals

- Reverting before the repairs are spent, or on an `env` row.
- Choosing the culprit: `eject-a-landings-culprit-by-its-failing-tests` does.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-2010`, `coding-loop/FR-2011`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/steward/policy.ex`: the action
  `revert` after `repair`.
- `packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex`: the
  revert through the queue's hotfix path and the reopened change.
