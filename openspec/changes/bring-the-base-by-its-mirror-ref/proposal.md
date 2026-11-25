## Why

An answer that says "bring main into the branch" did nothing on a checkout that has `origin/main` but no local `main`. The loop's merge step looks the base up by its branch name, finds no commit, and goes on as if the branch were current. The coder then reads a tree without the work it builds on and parks as blocked, and an answer and an opus turn are spent on a block that `main` had already cleared. The merge step is `Runner.bring_base/4` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1074` on current main); see `## Evidence`.

## Evidence

- MEASURED 2026-11-22 on dev1, RESHER loop: the checkout `~/loops/resher` had no local `main` branch, only `origin/main`. Run 152 task 2.3 (loop branch `501ac85f`) came back "blocked: 1.1, 1.2, 2.2 missing" although `main` had all three. 8 loop branches were 0 commits ahead of the base and stale; a helper fast-forwarded them by hand.
- MEASURED 2026-11-22 in this repository at `origin/main` `3e3ad4dfb`, by reading `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: `bring_base/4` (line 1073) sets `base = Git.commit(wt, st.brings)` and its first `cond` arm, `is_nil(base)`, goes to `restore_kept` with no merge, no event and no ask. `st.brings` comes from `Git.start_point/3` (`packages/lagrange_loop/lib/lagrange/loop/git.ex:57`), which returns the configured base name unchanged (`main`) unless `origin/green` is the same for the change. `Git.commit/2` is `rev-parse --verify main^{commit}`, which is nil when only `refs/remotes/origin/main` exists. `left_conflict/2` (line 3328) treats the same nil as "merged".
- `Git.fetch_base/2` (`packages/lagrange_loop/lib/lagrange/loop/git.ex:80`) fetches a remote only when the base reads `remote/branch`; for the bare name `main` it follows a local branch's upstream, so with no local branch it fetches nothing.

## What Changes

- **The base is merged by its mirror ref** (`coding-loop/FR-805`). The loop resolves the base to the ref it tracks: `origin/NAME` or `server/NAME` when the remote has that branch, else the local branch. The fetch, the ancestor test, the merge and the `base_merged` record all use that ref, so a checkout with no local `main` merges `origin/main`.
- **An unresolvable base is reported, not skipped** (`coding-loop/FR-806`). When neither the mirror ref nor a local branch resolves, `bring_base` returns an error naming the base and the refs it tried. The run parks with the ask `the base BASE cannot be resolved (tried REFS)` and the event `base_unresolved`, and the task does not start. `left_conflict` reads an unresolved base as not merged.

## Non-Goals

- A diverged local base: `coding-loop/FR-318` already handles it.
- Creating a local `main` in a loop checkout.
- The choice of base (`Git.start_point/3`): unchanged.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-805` and `FR-749`, the base-merge step of a task start and of an answer.

## Decisions

- Resolve by the mirror, because the loop tracks the mirror: the mirror is what other lanes land on and what the gates judge against.
- A missing base parks the run, not the loop: one run's bad ref must not stop the others.
