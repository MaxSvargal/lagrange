## Context

After a turn whose check passed, `close/6` ticks the task and commits through `TaskCommit`, which runs the repository's hooks (`coding-loop/FR-606`). A failed commit parks the run through `refused/5` with one ask for every cause.

## Evidence

MEASURED 2026-11-24 on 130.17.17.61, as dev2, on Lagrange main 526adf831:

- dev2 has no SELECT on `task_runs` or `events` of `lagrange_loop_dev1` (`ERROR: permission denied`), so the refusals of the last 24 h could not be counted from the store. They were read where a resumed coder turn of the dev2 seat received the refusal in its prompt: 2 of the 51 coder turns that the dev2 seat ran from 2026-11-23 08:40 to 2026-11-24 08:40 (`~/.claude/projects/-home-dev1-loops--loop-*/*.jsonl` of dev2) carry "hook refused the runner's task commit".
  - Slot `resher-95382337/1`, session `ef754a5c-188a-4234-99c9-bd3974f35647`, line 290: `git commit -q -F /home/dev1/loops/resher/.git/worktrees/4/TASK_COMMIT_MSG: fatal: Unable to create '/home/dev1/loops/resher/.git/worktrees/4/index.lock': File exists.` No hook ran.
  - Slot `resher-95382337/2`, session `c10fac15-6fb9-4de3-992f-f18ed8fbb5c6`, line 50 (RESHER change 223, task 2.1): the hook ran `precommit`, `red: precommit failed after 176.3s; an overload red: it reruns once`, `failed at load 68.95 over ceiling 24`, `check-178 refused the run (exit 75: ... load 46.99 at or over the ceiling 32 of 32 cores)`, `** (Mix) precommit: 1 failed, 0 skipped: precommit`, `the gate on tree dbdce7b26edc is red; the commit is refused`.
- Both were parked with the person ask "Answer `subject: TEXT` ... or say what to change" (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2451-2454`).
- `/home/dev1/loops/_loop/gates` held 217 check logs written in those 24 h and 0 logs whose name carries tree `dbdce7b` at any time. A runner check log is named `RUN-GATE-TREE7[-N].log` (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:408-427`), so the committed tree was not the tree a runner check ran on.
- Host load during the refusal window: the turns of 2026-11-23 to 2026-11-24 print load averages of 40 to 108 on 16 cores (for example "load average was 80.71 / 94.95 / 108.34 on 16 cores", RESHER change 11 task 3.8, 2026-11-24 00:00); `/proc/loadavg` read 66.35 at 09:06 on 2026-11-24.

## Goals / Non-Goals

**Goals:** a refused runner commit is parked as what it is; the trees of a commit are recorded.

**Non-Goals:** changing the hook, or the verdict it reuses.

## Decisions

### D1. Read the output in a fixed order

1. A line matching `Unable to create '.*index\.lock': File exists` is `git_lock`. The runner sleeps 30 s and commits once more; a second failure of the same kind parks with `machine(:git_lock, ...)`: "the machine failed the gate (git_lock): another git process holds LOCK; then answer with mix lagrange.loop answer".
2. A stale build that `coding-loop/FR-745` names keeps FR-745's path.
3. Else `Gate.parse(output, 1)`. An `environment` kind parks with `machine/2`, the path a check takes (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2185-2192`), so the retry of `coding-loop/FR-796` applies. Findings of agent steps go to `ladder/8` as a red check's findings do, with the kept tree as the turn's tree. Findings of person steps take `person_park`.
4. Else, an output with no step: today's FR-606 ask.

Alternative rejected: retry every refused commit once. A real `commit-msg` refusal would be retried for nothing, and a named red would be hidden for 30 s more.

### D2. The trees of a commit

`close/6` keeps the tree its passing check ran on (`Worktree.snapshot_tree/1` before the tick) as `checked_tree`, and the tree of the index after staging as `commit_tree`. Both go into the `closed` event or the refusal's `verdict` event; when they differ, `git diff --name-only CHECKED COMMIT` goes in as `differs`. No behaviour depends on them yet: they measure how often the hook cannot reuse the verdict.

## Risks / Trade-offs

- A named step red in the hook is sent to the coder as a repair; when the hook's red is the load, as in the second example, the coder sees a timeout. Gatehouse marks an overload rerun that cannot run as `environment` only where `overload.ex` does; the rest is the subject of `scale-test-waits-by-the-host-load` (`testing/FR-1484`).
