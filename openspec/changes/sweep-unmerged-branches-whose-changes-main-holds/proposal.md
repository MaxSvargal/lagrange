## Why

The owner asked on 2026-11-24 for "proposals to automate platform processes, make work with the platform faster and more efficient". The orchestrator met this gap by hand: the mirror holds 380 unmerged branches (`git branch -r --no-merged origin/main` on `origin/main` 526adf831), and a triage found that 15 of 18 draft branches only carry changes that `main` already holds, approved or archived. Finding them took a person reading branch after branch, and no command moves a settled branch out of the way, so the next triage starts from the same 380.

The nearest command is approved and unbuilt: `mix gatehouse.branches` (`coding-loop/FR-401`, `openspec/changes/show-branch-drift-against-main/specs/coding-loop/spec.md:3`). It lists only `lane/*` branches, shows drift, and prints a delete command it does not run. It does not read what state `main` holds each change in, and it never moves a branch. `mix gatehouse.lanes.prune` (`packages/gatehouse/lib/mix/tasks/gatehouse.lanes.prune.ex:5`) removes worktrees, not branches of the mirror.

### Open changes matched

- `show-branch-drift-against-main` (main, approved, `coding-loop/FR-401`, 0 of its tasks ticked): drift columns for `lane/*`. This change cites it and does not edit it. It adds a second command with its own rows; when FR-401 lands, the sweep may print its drift columns, and nothing in this change waits for it.
- `see-the-unlanded-lanes` (retired, named in FR-401's Why): not repeated.
- `keep-lanes-from-filling-the-disk` (main, approved): prunes worktrees by disk pressure. Different object.
- No draft under `origin/draft/*`, `origin/lane/*` or `origin/land/*` carries a branch sweep (searched 2026-11-24, see design.md, `## Evidence`).

## What Changes

- **`coding-loop/FR-828`: `mix gatehouse.branches.sweep` lists each unmerged branch with the state of its changes on `main`.** One row per unmerged branch of the remote (any prefix, except `archive/`), with its tip age and, for each change directory the branch adds or modifies under `openspec/changes/`, that change's state on `main`: `archived`, `approved`, `in-progress`, `draft` or `absent`. A branch is `settled` when it has at least one change, every change is `archived` or `approved` on `main`, and every path it changes against the merge base lies under `openspec/`. The command changes no ref.
- **`coding-loop/FR-829`: `--archive` renames each settled branch to `archive/<name>` and reports what it moved.** The renamed branch keeps its tip: the archive ref is pushed without force, read back and compared, and only then is the old name removed with a lease on its tip. A branch younger than a day, a branch holding a change with a live claim ref, `main`, `green` and a branch whose archive name is taken at another tip stay where they are and are named with the reason. Nothing is deleted: every commit stays reachable from the `archive/` ref.

## Non-Goals

- Deleting any branch or commit, or any `git branch -D`. The archive names are the convention already on the mirror (`archive/lane/steward-train`).
- Judging a branch that carries code, or a change `main` lacks or holds as `draft`. Those stay, with the reason printed.
- Drift counts and conflict paths: `coding-loop/FR-401`.
- Removing local branches or worktrees: `mix gatehouse.lanes.prune` (`testing/FR-1060`).

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-828` and `coding-loop/FR-829`, the sweep report and the archive move.

## Impact

- App: gatehouse_openspec.
- Code: new `packages/gatehouse_openspec/lib/gatehouse/open_spec/branch_sweep.ex` and `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.branches.sweep.ex`.
- Tests: new `packages/gatehouse_openspec/test/gatehouse/open_spec/branch_sweep_test.exs`.
- Operator: one command and one report replace a hand triage; the mirror's branch list shrinks by the settled branches.

## Consumers

- The orchestrator's triage of the mirror (today by hand, 2026-11-24). Cost: one report. Escape hatch: without `--archive` nothing moves.
- Every product repository that runs gatehouse: it reads that repository's own mirror and `openspec/changes`. Cost: none unless run.
