## Why

Work waits on unlanded lane branches, and the tools see only the checkout they run in. On 2026-11-05 the repository held 83 local `lane/*` branches. 68 had no commit `main` lacks, and 15 were unlanded, 6 of them older than a day. Two failures came from that.

- `mix openspec.id.next` handed out ids that unlanded lanes already declared, and two agents skipped ids by hand. `Gatehouse.OpenSpec.IdNext.declared/3` runs `git grep` over the current checkout's tracked files only (`packages/gatehouse_openspec/lib/gatehouse/open_spec/id_next.ex:76-92`). Its own doc says two authors asking at once get the same answer (`id_next.ex:7-9`).
- Lanes drift and nothing says so. `harden-the-shared-host` exists only on `lane/guest-roles`. `lane/gates` is 18 commits ahead of `main` at `ea550ce8` and 302 behind, and `git merge-tree` lists 10 conflicting paths, where an earlier read today counted 9. Lanes that are stale copies of `main` stay listed beside real work.

Landing them is a scratch script. On 2026-11-05 it merged each lane `--no-ff` onto `origin/main` in a landing worktree, ran a hand-picked preflight, then pushed, and the pre-push hook ran the 25-minute `mix prepush`. Of 51 landing logs under `/tmp/claude-501/land-*.log`, 22 end in a push the hook rejected. The first failed step was `affected` in 13 of them, and `package_surface`, `sobelow` and `openspec.check` in 2 each. Each failure cost up to 25 minutes and stopped every lane behind it. The script has its own defects.

- Its exit code is lost under `| tail`, which its own header admits (`land.sh:3`).
- It is zsh (`land.sh:1`, `print -l ${(f)conflicted}` at `:11` and `:20`) and was run with bash. Under bash `print` fails, `other` is empty, and a real conflict takes the generated-file branch, so it ends as exit 3 "commit failed" (`:18`) instead of exit 4 naming the paths (`:20-22`).
- Its preflight is a list in the script (`:32`, `:37`), so a new gate step never joins it.
- It takes no heavy-run lock, and the hook's prepush runs inside `git push` with the SSH connection open (`:42`).

Depends on: `make-the-gates-agree` for the generated-file table (`testing/FR-1007`) and the static and test stages (`testing/FR-939`), and `protect-the-dev-machine` for the worktree command (`testing/FR-1024`). The id allocator and the drift report depend on neither.

## What Changes

- **The id allocator reads unlanded lanes.** `mix openspec.id.next` takes ids declared on each local and remote `lane/*` branch that `main` does not hold, as well as the checkout's own (`testing/FR-1023`).
- **`mix lagrange.lanes` reports drift.** One row per unlanded lane gives its age, its ahead and behind counts against `main`, its conflicting paths and the OpenSpec changes only it holds. A lane older than a day is flagged. Lanes `main` already holds are counted, with the delete command printed and not run (`testing/FR-1026`).

- **`mix lagrange.land` lands lanes one at a time.** Each lane starts from a landing worktree reset to the remote `main`, so a rerun after a crash starts clean. A conflict in a registered generated file is rewritten by its writer, and any other conflict refuses that lane alone. A failing lane does not stop the lanes after it (`testing/FR-1027`).
- **The landing runs the push gate itself, under the machine's lock.** No preflight list exists. The landing runs `mix prepush` in the landing worktree inside `Gatehouse.HeavyRun.hold/2`, ending at the first failed step or test partition, and pushes only what passed. The hook then finds every step passed on that tree (`testing/FR-1028`).
- **One verdict line, and the local `main` moves last.** The last line gives the exit code, its meaning and each lane's outcome. The checkout on `main` is fast-forwarded only after the remote holds the pushed commit (`testing/FR-1029`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: which branches the id allocator reads, the lane drift report, and how a lane lands.

## Impact

- `gatehouse`: `Gatehouse.Branches` (new), reading unlanded lane tips through `git for-each-ref`, `git rev-list` and `git merge-tree`; `mix gatehouse.branches`.
- `gatehouse_openspec`: `Gatehouse.OpenSpec.IdNext.declared/3` greps each unlanded lane tip too.
- Root `mix.exs`: the alias `"lagrange.lanes": ["gatehouse.branches"]`, beside `openspec.id.next` (`mix.exs:74`).
- `.gatehouse.exs`: `branches: [lanes: "lane/*", trunk: "main", stale_after_hours: 24, landing: "../landing"]`.
- `gatehouse`: `Gatehouse.Land` and `mix gatehouse.land`, aliased `lagrange.land`; a fail-fast mode for `Gatehouse.Gates.run/2` and the `affected` step's partitions.
- The scratch `land.sh` goes once the command lands. It was never tracked.

## Non-Goals

- Deleting or rebasing a lane. The report prints commands and runs none.
- Landing in a remote runner. `stop-the-gates-reporting-green` owns the remote workflow, and this command is the local path until it exists.
- Batching lanes into one push. Design D6 says why.
- Reading uncommitted work in other worktrees. Ids an agent has written and not committed stay invisible. A follow-up can add linked worktrees once the branch read has run for a week.
- Changing `verification/FR-070`'s duplicate check. It keeps reading the checkout's own changes.

## Assumptions

- A lane is a branch under `refs/heads/lane/` or `refs/remotes/*/lane/`. It is unlanded when its tip is not an ancestor of `main`. A squash landing leaves a lane that looks unlanded, and its conflict count against `main` shows it.
- "Lanes older than a day" means the lane's tip commit is more than 24 hours old.
- `git merge-tree --write-tree` writes objects and no ref, index or worktree file, so the report changes nothing a person sees.
- "Safe to rerun" means a rerun with the same lanes converges on the same remote `main`. A lane a crashed run already pushed counts as landed.
- The landing worktree keeps its own ignored `deps` and `_build` across resets, created by `mix gatehouse.worktree` (`testing/FR-1024`) when absent.

## Consumers

- Reelsberry and Axonn: take both through their pin (`mix.lock`), and their lanes read the same way.
  Cost: one `git grep` over the lane tips per id request, and one `merge-tree` per unlanded lane per report.
  Escape hatch: `branches: [lanes: nil]` in `.gatehouse.exs` restores today's checkout-only read.
- Agents landing Lagrange lanes: replace `land.sh` with `mix lagrange.land`.
  Cost: one full push gate per lane instead of one per batch.
  Escape hatch: a person can still merge and `git push` by hand, and the hook still gates it.
