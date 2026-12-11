## Why

A loop owner's checkout (`~/loops/<repo>`, the repository root of the loop's watch) is meant to follow its mirror. On 178 on 2026-12-11 both `/home/gate/loops/resher` and `/home/gate/loops/lagrange` had `HEAD` detached. The watch moves `refs/heads/main` with `git update-ref` while `HEAD` is detached (`Lagrange.Loop.Git.move/3`), in `packages/lagrange_loop/lib/lagrange/loop/git.ex:233`, so the work tree, and its `mix.lock`, stayed at the old commit; every push to `main` then restarted the watch (exit 75) and recompiled it. On 2026-12-10 the orchestrator ran `mix lagrange.loop hold` in `/home/gate/loops/resher`, which left local commits the mirror lacked.

## Evidence

- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml`, step "A clean checkout is fetched and detached at the mirror's row branch" (commit fcd53d0304, `stabilize-the-loop-and-main-gate` 8.1), ran `git checkout --detach "$want"`. That contradicts `deployment/FR-253` in `openspec/specs/deployment/spec.md` (on the row's branch: fast-forward or `reset --keep`; clean and behind: switch to the row's branch; S6). The detach comes from the draft delta of `stabilize-the-loop-and-main-gate` (design D5), which was never approved.
- `Lagrange.Loop.Git.move/3` resets with `--keep` only when the checkout is on the branch; otherwise it runs `update-ref`, which leaves a detached work tree behind.
- `Lagrange.Loop.FileHold.write/5` runs `git commit` in the invoking checkout and pushes nothing.
- No requirement gives the health pass a check of a loop checkout's branch or of commits its mirror lacks; no requirement refuses a commit in a watch's repository root.

## What Changes

- **On the row's branch (`deployment/FR-253`, modified).** A clean loop checkout is put on the row's branch at the mirror's branch (`git checkout -B BRANCH --track origin/BRANCH`) from a detached `HEAD`, another branch or the row's branch behind or diverged by patch. A local row branch holding a commit the mirror lacks by patch, or a dirty work tree, keeps the checkout and is named. Other local branches keep their commits; a commit only a detached `HEAD` held is kept under `refs/kept/` first (`deployment/FR-523`). This supersedes design D5 and the `deployment/FR-253` delta of `stabilize-the-loop-and-main-gate`, and the "detached" wording of `deployment/FR-523/S1`; those drafts drop them before they are archived.
- **Detection (`deployment/FR-2767`).** The health collector names each `~/loops/NAME` checkout of a loop account that is not on the branch its row gives, or whose `HEAD` holds commits no ref of its `origin` holds, in `checkout-ACCOUNT.txt`; the health pass raises one `checkout:` alert per line naming the checkout. The health unit passes the rows' branches as `LAGRANGE_LOOP_BRANCHES`.
- **Refusal (`coding-loop/FR-2768`).** The watch marks its repository root with `lagrange.watchRoot = true` in the checkout's git config when it starts. `hold`, `unhold` and `approve` refuse to commit in a checkout so marked, or one whose mark cannot be read, naming that the commit belongs in a work checkout pushed to the mirror. `priority` commits in a temporary worktree and pushes it first, so it is left as it is.

## Non-Goals

- `Lagrange.Loop.Pin` and `warm.ex` (lane lgpinwarm-1211) and the chmod steps of `repo.yml` and `seatdisk()` of `lagrange-health-units` (lane lghostio-1211).
- Converging 178: the orchestrator converges after landing.
- The watch's own item for a local base ahead of the mirror (`coding-loop/FR-595`, `wake-the-orchestrator-when-local-main-is-ahead-of-the-mirror`): it reads the owner's workstation base against the `handback:` remote; this change reads every loop owner's checkout from the host, detached ones included.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-253` (modified), `deployment/FR-2767` (added).
- `coding-loop`: `coding-loop/FR-2768` (added).
