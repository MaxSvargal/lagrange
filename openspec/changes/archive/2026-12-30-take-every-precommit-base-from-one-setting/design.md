## Context

`Gatehouse.Base.resolve/1` orders `--base`, `GATEHOUSE_BASE`, `.gatehouse.exs`, then the local `main`. Steps written outside it (`lagrange.migrations.check`, the quarantine and risk reads, `lane_done`) name `main` or `origin/main` themselves. A checkout whose `main` is held by another worktree cannot move it, so the two readings of "main" part ways.

## Evidence

- `packages/lagrange_kernel/lib/mix/tasks/lagrange.migrations.check.ex:114`: `System.cmd("git", ["merge-base", "main", "HEAD"], ...)`.
- `packages/gatehouse/lib/gatehouse/base.ex:50-56`: `resolve/1` ends in `{"main", :default}`.
- `packages/gatehouse/lib/gatehouse/tests/risk.ex:80`: `git(root, ["merge-base", "HEAD", "origin/main"])`.
- 2026-11-25, lane `rsmetakey-1125`: one precommit, two bases, see the proposal.

## Decisions

- **D1. One resolver.** `Gatehouse.Base.ref/1` is the only reader. Its default is the origin default branch: `refs/remotes/origin/HEAD` when set, else `origin/main` when it exists, else the local `main`. The local branch is the last resort because it is the one a checkout cannot keep current.
- **D2. Steps take the ref, not a name.** `lagrange.migrations.check`, quarantine, risk and lane_done call `Gatehouse.Base.ref/1`. A literal `main` or `origin/main` in a step is a source-rule finding.
- **D3. Product variables are aliases.** `RESHER_BASE_REF` sets `GATEHOUSE_BASE` for the run when the latter is unset; when both are set and differ, the precommit refuses (`testing/FR-1556/S4`).
- **D4. Print the base.** Each step that uses it prints the ref and its source (`:flag`, `:env`, `:config`, `:default`), so a red names its base.
- **Rejected: fast-forwarding the local `main` in the hook.** The branch may be checked out in another worktree, and a hook that moves a branch changes more than the commit.

## Risks / Trade-offs

- A host with no remote falls back to the local `main`: today's behaviour.
- A repository whose default branch is not `main` reads `origin/HEAD`; with it unset the fallback is `origin/main`, then `main`.

## Open Questions

None.
