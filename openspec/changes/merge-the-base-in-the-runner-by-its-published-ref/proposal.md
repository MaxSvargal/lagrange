## Why

A coder that is told "merge main 47455a80" ends in a blocked run: the product's protected-paths hook lets a `git merge` through only for a published ref, and a bare sha is not one. The orchestrator's answer text names the sha, the hook refuses it, and the run parks again. Two further asks name `origin/green` as the base to merge, although the product's base is `main` (`lagrange@fc93b5d25:packages/lagrange_loop/lib/lagrange/loop/git.ex:62` takes green only as a start point, and the merge step of `lagrange@fc93b5d25:packages/lagrange_loop/lib/lagrange/loop/runner.ex:1246` merges `st.brings`). The merge is the runner's job, not the coder's.

Open drafts and approved changes checked first (`published ref`, `merge origin/main`, `origin/green`, `base ref green`, `protected_paths` over proposals and designs): `bring-the-base-by-its-mirror-ref` (approved, `coding-loop/FR-805`/`FR-806`) makes the runner merge `origin/NAME` when there is no local branch, but does not touch an answer that tells the coder to merge; `stabilize-the-loop-and-main-gate` (approved) defines the `origin/green` start point; `guard-an-agents-writes-from-the-readonly-setting` and `run-every-agent-guard-from-one-hook-entry` (approved) own the hook and are not changed here. None covers the answer text or the base-conflict item.

## Evidence

- MEASURED 2026-11-28 (RESHER inbox triage, `~/lanes/rsinbox-1128.md`, section D3): runs b3a5b7f5 (loop 8c6f3cf9), a9c01e2f (loop 6518486f) and 2e7cad5f (loop 0db9e9ea) were answered "merge main 47455a80" and ended with `protected_paths.sh refused git merge`.
- MEASURED 2026-11-28 (same file, section D4): loops 0db9e9ea and efca5434 ask to "merge origin/green" (green 98d3675c, main 447a856c); status lines of runs 4e843d68, e345850b, b4061b7b and 2ac622dc. The product's `.gatehouse.exs` says `base: main`.
- Code: the merge step is `bring_base/4` (`lagrange@fc93b5d25:packages/lagrange_loop/lib/lagrange/loop/runner.ex:1246`); the start point is `Git.start_point/3` (`lagrange@fc93b5d25:packages/lagrange_loop/lib/lagrange/loop/git.ex:61`).

## What Changes

- **`coding-loop/FR-1606`: the base comes in through the runner, as a published ref.** When a base-conflict or stale-base item is answered, the runner merges the product's base itself, as `origin/NAME` (or `server/NAME`), before it resumes the coder. The item and the answer text the runner prepares name that ref, never a bare sha.
- **`coding-loop/FR-1607`: the base is the product's, and a green ref is not one.** The ref the runner merges is read from the product's `.gatehouse.exs` `base:`. A request to merge `origin/green` where the base is `main` is refused with a line naming the base, and the runner merges the base instead.

## Non-Goals

- Changing the protected-paths hook or what it lets through.
- The `origin/green` start point of a new loop (`stabilize-the-loop-and-main-gate`).
- The mirror-ref lookup of `bring-the-base-by-its-mirror-ref`; this change uses it.

## Capabilities

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1606` and `coding-loop/FR-1607`, beside `coding-loop/FR-805`.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (`bring_base/4` and the answer path): every parked run with a base conflict.
  Cost: one `git merge` by the runner instead of a coder turn.
  Escape hatch: none needed; a base that merges clean changes nothing.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Runs blocked by a refused `git merge` of a bare sha (2026-11-28) | 3 | 0 |
| Items asking to merge `origin/green` (2026-11-28) | 2 loops | 0 |

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, `packages/lagrange_loop/lib/lagrange/loop/git.ex`.
