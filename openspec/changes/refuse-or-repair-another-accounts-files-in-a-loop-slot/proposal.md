## Why

Slot prepare is `lagrange@b95fb3eac:packages/lagrange_loop/lib/lagrange/loop/slot.ex:165` (see `## Evidence`). Files owned by another account inside a loop slot make the slot unusable for the account that runs the loop, and the loop only learns it as a generic failure. The slot prepare repairs `_build` trees of another owner (`Slot.own_build/2`) and nothing else. Files that a different account (dev2) wrote elsewhere in the tree, such as the Ansible collections install cache `packages/lagrange_host/priv/ansible/.collections`, stay: `git clean` of the slot cannot remove them, and each loop that tried that slot failed.

Open drafts checked first (`owned by`, `another owner`, `slot` over open proposals): `add-a-product-to-a-loop-host` and `derive-a-hosts-gate-settings-from-its-facts` name slots only as a pool size. `install-the-starters-collections-from-a-cache-and-run-what-a-green-rerun-skipped` (draft on lane/lgdrafts-1128, not on main at this branch's base) covers where the collections are installed, not the slot's refusal. Approved `coding-loop/FR-667` records a worktree that cannot be placed, but names no file.

## Evidence

- REPORTED by the orchestrator 2026-11-28 (not measured by this lane, which does not scan homes): 4 loops of `place-sandboxes-on-a-remote-gateway-first` failed until the files owned by dev2 under dev1's loop slots and worktrees were removed by hand, among them `packages/lagrange_host/priv/ansible/.collections`.
- Code: `switch/4` runs `git clean -q -ffdx -e deps/ -e _build/` (`lagrange@b95fb3eac:packages/lagrange_loop/lib/lagrange/loop/slot.ex:165`) and then repairs only `_build` (`lagrange@b95fb3eac:packages/lagrange_loop/lib/lagrange/loop/slot.ex:167`, `own_build/2` at `:186`, which runs `find` under `_build` only). An ignored file another account owns in a directory this account cannot write is not removed by the clean, and the error is not named by file.
- Code: `not_placed/3` records `worktree_failed` with the reason text (`lagrange@b95fb3eac:packages/lagrange_loop/lib/lagrange/loop/runner.ex:378`), so the failure is recorded, but the reason names no path.
- REPORTED by lane lgready-1128 (`~/lanes/lgready-1128.md`, "Starting point" and risk text D4; read there with `mix lagrange.loop log 7e35e9a2`, read only, not re-read by lane lgriskdrafts2-1128): loop 7e35e9a2 of `admit-only-ready-worktrees` recorded event 23433 `worktree_failed`, reason `warning: failed to remove packages/lagrange_host/priv/ansible/.collections/... Permission denied`, then `loop_ended exit=20 outcome=failed`, before any turn. The lane's text asks that such a placement end as `environment` with the path and the owner named, so the change is retried and not counted failed; the approver decides whether `{:error, {:foreign_files, paths}}` ends the run as `environment` (the cause is another account, not the change).

## What Changes

- **`coding-loop/FR-1599`: the slot prepare names, and repairs where it can, files of another owner.** After the clean, `switch/4` lists the files of the slot not owned by this account, outside `_build` (which `own_build/2` handles). A file in a directory this account owns is removed and logged as repaired. When a file cannot be removed, the prepare returns `{:error, {:foreign_files, paths}}` naming up to ten paths with their owner, and the loop's `worktree_failed` reason carries them.

## Non-Goals

- Changing another account's files with `sudo`.
- Preventing the other account from writing into dev1's slots.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1599`, beside `coding-loop/FR-745` and `coding-loop/FR-667`.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/slot.ex`: every loop slot prepare.
  Cost: one ownership scan of the slot's tracked-ignored files per prepare, bounded to the repository root without `deps/` and `_build/`.
  Escape hatch: none needed; a clean slot has no foreign files.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Loops failed by a file of another owner in a slot (2026-11-28) | 4 of one change | 0 unnamed |

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/slot.ex` (`switch/4`, a `foreign_files/2` scan).
