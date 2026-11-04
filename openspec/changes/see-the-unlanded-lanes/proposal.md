## Why

Work waits on unlanded lane branches, and the tools see only the checkout they run in. On 2026-11-05 the repository held 83 local `lane/*` branches. 68 had no commit `main` lacks, and 15 were unlanded, 6 of them older than a day. Two failures came from that.

- `mix openspec.id.next` handed out ids that unlanded lanes already declared, and two agents skipped ids by hand. `Gatehouse.OpenSpec.IdNext.declared/3` runs `git grep` over the current checkout's tracked files only (`packages/gatehouse_openspec/lib/gatehouse/open_spec/id_next.ex:76-92`). Its own doc says two authors asking at once get the same answer (`id_next.ex:7-9`).
- Lanes drift and nothing says so. `harden-the-shared-host` exists only on `lane/guest-roles`. `lane/gates` is 18 commits ahead of `main` at `ea550ce8` and 302 behind, and `git merge-tree` lists 10 conflicting paths, where an earlier read today counted 9. Lanes that are stale copies of `main` stay listed beside real work.

## What Changes

- **The id allocator reads unlanded lanes.** `mix openspec.id.next` takes ids declared on each local and remote `lane/*` branch that `main` does not hold, as well as the checkout's own (`testing/FR-1023`).
- **`mix lagrange.lanes` reports drift.** One row per unlanded lane gives its age, its ahead and behind counts against `main`, its conflicting paths and the OpenSpec changes only it holds. A lane older than a day is flagged. Lanes `main` already holds are counted, with the delete command printed and not run (`testing/FR-1026`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: which branches the id allocator reads, and the lane drift report.

## Impact

- `gatehouse`: `Gatehouse.Branches` (new), reading unlanded lane tips through `git for-each-ref`, `git rev-list` and `git merge-tree`; `mix gatehouse.branches`.
- `gatehouse_openspec`: `Gatehouse.OpenSpec.IdNext.declared/3` greps each unlanded lane tip too.
- Root `mix.exs`: the alias `"lagrange.lanes": ["gatehouse.branches"]`, beside `openspec.id.next` (`mix.exs:74`).
- `.gatehouse.exs`: `branches: [lanes: "lane/*", trunk: "main", stale_after_hours: 24]`.

## Non-Goals

- Deleting or rebasing a lane. The report prints commands and runs none.
- Reading uncommitted work in other worktrees. Ids an agent has written and not committed stay invisible. A follow-up can add linked worktrees once the branch read has run for a week.
- Changing `verification/FR-070`'s duplicate check. It keeps reading the checkout's own changes.

## Assumptions

- A lane is a branch under `refs/heads/lane/` or `refs/remotes/*/lane/`. It is unlanded when its tip is not an ancestor of `main`. A squash landing leaves a lane that looks unlanded, and its conflict count against `main` shows it.
- "Lanes older than a day" means the lane's tip commit is more than 24 hours old.
- `git merge-tree --write-tree` writes objects and no ref, index or worktree file, so the report changes nothing a person sees.

## Consumers

- Reelsberry and Axonn: take both through their pin, and their lanes read the same way.
  Cost: one `git grep` over the lane tips per id request, and one `merge-tree` per unlanded lane per report.
  Escape hatch: `branches: [lanes: nil]` in `.gatehouse.exs` restores today's checkout-only read.
