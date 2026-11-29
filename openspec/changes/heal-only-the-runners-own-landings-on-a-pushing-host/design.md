## Context

Risk texts D1 and D2 of lane lgready-1128 (`~/lanes/lgready-1128.md`, "Risks as draft texts"). The brief asked to extend the FR-892/893 draft if it was open; it is approved now (`push-the-lagrange-loops-landings-to-its-mirror`, status approved), so D1 is a follow-up of the landed heal that names FR-892 instead.

## Decisions

- D1: the push test reads the loop settings the watch already holds (`config[:push]`), the same value `Land.follow/3` reads at `lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/watch.ex:93`; no new setting.
- D2: the item key is `heal_unpushed:BASE`, addressed to the person like FR-883's `diverged:BASE`; an open `diverged:BASE` item for the same base is closed first, so one item stands per base.
- D3: the trailer is written where `Git.runner_env/0` is used for a commit, as `--trailer Loop-Run=RUN_ID` (or the message's trailer block for `commit-tree`); `Git.local_only/3` adds it to the fields it lists.
- D4: commits made before this change carry no trailer; on the first tick after it lands such a divergence is not healed and goes to the person, once.

## Evidence

- Code read on origin/main: `lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/watch.ex:93` (push only when `config[:push] == true`), `lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/watch.ex:1574` (`heal/5`), `lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/watch.ex:1593` (`runner_commit?/2`), `lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/watch.ex:1603` (`refs/loop/diverged/` ref per heal), `lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/git.ex:9` (`@runner_env` sets actor and loop, no trailer), `lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/worktree.ex:263` (task commit with the runner env).
- Read in `openspec/changes/push-the-lagrange-loops-landings-to-its-mirror`: status approved, tasks 0 of 3 ticked.
- REPORTED by lane lgready-1128, not re-measured: the loop host's `~/loops/lagrange/.gatehouse.exs` carries no `push:`; on 2026-11-28 its main was not diverged (`rev-list --left-right --count main...origin/main` gave `0 0`), so no heal cycle has been counted yet. Task 1.1 counts `refs/loop/diverged/*` refs on the loop host first.
