## Context

The plugin's `gate-worker.sh` runs `mix gatehouse.run precommit` in a shadow after each commit, reads the failed steps from the run's output, and appends one row to `verdicts.jsonl` (`packages/gatehouse_openspec/priv/claude_plugin/scripts/gate-worker.sh:82` takes the status; `:94` to `:97` make a failed row when the list is empty; `:100` to `:104` write it). The commit hook refuses a commit whose parent's last row is `failed`.

## Evidence

MEASURED 2026-11-25 on 130.17.17.61 as dev2:

- `~/orch/ciroute-1125.md:26`: "Found and fixed by dev1: exit 75 after a seat line (a lost run that never answered) was recorded as the commit's red and refused the next commit. New S7, red on dev2's code, green after."
- Lane shadowcopy-1125 reported the same red on its base tree (brief of lane draftchecks-1125, item c); the shadowcopy branch (`467d09ede`) labels a dependency that did not compile as the environment's, a different cause with the same effect.
- `packages/gatehouse/lib/mix/tasks/gatehouse.run.ex:19`: an `environment` step "adds its `kind` ... and the run exits 75".

MEASURED 2026-11-25 on 130.17.17.61 as dev1 (lanes slotown-1125 and slotfix-1125), the crash case of the third bullet of `## What Changes`:

- Line 24 of the dev1 clone's `verdicts.jsonl` is `"status":"failed"`, `"gate":"precommit"` for tree `78a48739761d633e2e13bf0eb20ef4b3f6d473fe` (commit 377cf2b1b), with the one made-up step `mix gatehouse.run precommit` and the finding `(mix 1.20.4) lib/mix/tasks/compile.all.ex:75: Mix.Tasks.Compile.All.do_run/2`, a stack line. No gate step failed: the lane had removed its worktree while the worker still compiled, and mix ended with `could not get current working directory`.
- Lane slotfix-1125 then merged that branch. Its merge had the same tree, so the hook refused its first commit for that row. The way out was the `--amend` the hook names, which put the first task into the merge commit 15fdfdb60; no tree and no edit was at fault.
- The same made-up row comes from any end of the runner with no failed step: `gate-worker.sh` writes it at `packages/gatehouse_openspec/priv/claude_plugin/scripts/gate-worker.sh:95`.

MEASURED 2026-11-25 on 130.17.17.61 as dev2 (RESHER lane rspgmax2-1125, report line 6 of dev2 `~/orch/rspgmax2-1125.md`, a file outside the repository):

- Commit 0c7028c3 of lane rspgmax-1125 had tree 17006b41 with a precommit row `failed` whose finding was "could not compile dependency :phoenix_live_dashboard" (06:01Z). No step of the tree's own code was named. The hook refused every commit on top of that tree; the lane's only way out was `git commit --amend`, which folded task 1 into 0c7028c3 (commit 27ef63a9).
- A local re-judge of that parent tree with `mix gatehouse.run precommit` did not help: the first run was killed at the 2 h tool cap; the second went red after about 2 h at load 95 to 115 on one test, the RESHER liveness test at line 224, which passed alone 3 times and failed under load. Load made the tree's own verdict unreachable, so a lane could not clear the row either by fixing or by re-judging.
- `packages/gatehouse_openspec/priv/claude_plugin/scripts/gate-worker.sh:100` to `:104` write the row; `:90` to `:95` are the only place a status other than `ok` and `failed` could be chosen, and none is.

## Decisions

### D1. Three statuses

`ok`, `failed` (a step failed), `environment` (exit 75, or a non-zero exit with no failed step). The row holds `kind` (from the run's `environment` line, else `runner`) and `log`.

### D2. The hook

A parent whose last row is `environment` is treated as having no verdict: the commit passes, and the hook prints `parent tree T: no verdict (environment: KIND), the background gate runs it again`.

### D3. One retry

After an `environment` row of a kind other than `disk`, the worker runs the same tree once more when the host's load allows; the second row decides.

### D4. A dependency that did not compile is the environment's

A run whose only failing finding is a dependency compile failure (`could not compile dependency`) and which names no failed step of the tree's own code is recorded as `environment` with kind `deps`, like an exit 75. A red with a named failing test or check stays `failed`, also when the test failed only under load: the worker cannot tell that from a real fault, and the retry (D3) and the prepush judge it again.

## Risks / Trade-offs

- [A real red hides behind a runner crash] -> the second run and the prepush both judge the tree again; a crash with failed steps is `failed`.
