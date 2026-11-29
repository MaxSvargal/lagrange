## Context

Brief of lane lgnoask-1129 (2026-11-29): the runner settles mechanical stops itself, so a coder session never stops, waits and reloads its context for them. The steward answers by its rules at zero tokens, but only after the stop.

## Decisions

- D1: every settle reuses a path the runner already has, and none adds a new one. Base moves go through `Lagrange.Loop.BaseRule`, whose lock rule loses its branch-history test. The empty commit goes through `committed/4`, which already makes a locked commit once more (`coding-loop/FR-826`). The harness retry goes through `ticked_check/4`, the check a turn is judged on. The notice for each is the `rule_answer` row of `coding-loop/FR-364`, whose `AskStream.rule_answered/3` now takes its fields as a map.
- D2: the lock is the base's even when the branch changed it. The branch's own new entries come back through the refetch, `Worktree.prepare/2` running `deps.get`, and are amended into the merge commit before the gate judges it. A refetch that fails leaves the ask, as before.
- D3: `tasks.md` and `measurements.md` keep both sides through `git merge-file --union` over the index stages, the same result a `merge=union` attribute gives. A side that deleted the file leaves the conflict.
- D4: an empty task commit is settled only when the worktree is clean and HEAD already ticks the task. Then the work is on the branch, and the passing check ran on that tree. Any other refusal parks as before.
- D5: a harness red is checked again, not given another coder turn: the turn's tree is unchanged and the fault is in the gate's machine. The seat is the one the route picks. For `not_ready` and `slot` the refetch runs first. A third red parks with the old ask text (`coding-loop/FR-525`'s log and line) plus a fixed tail naming the cause. That tail is the cause's shape, so one `answer --cause` covers every run of it.

## Evidence

- MEASURED 2026-11-29 about 11:15 MSK, read-only `mix lagrange.loop inbox` as dev1, brief of lane lgasks-1129: RESHER asks: coder-blocked 67, harness 22 asks plus 46 waits, hook-refused "nothing is staged" 12, base-moved conflicts in `mix.lock` 8. Lagrange asks: coder-blocked 71, hook-refused 13. RESHER's standing is `base_moved: :ask`.
- MEASURED 2026-11-29, `mix lagrange.loop log e64b353e` (Lagrange): run 2095f177, task 2.1 of `keep-the-lanes-moving-around-a-red`, checked green on tree f771285ae, refused with "nothing is staged". Its closing note says the task was "already ticked in effd01ae0" and the turn changed nothing.
- Per-class counts and the tokens resumed sessions spend before their first edit are in lane lgnoask-1129's report, section "Stops".
- Code read on main 4c48c58f6: `lagrange@4c48c58f6:packages/lagrange_loop/lib/lagrange/loop/runner.ex:1264` (the rule answer parks first), `lagrange@4c48c58f6:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2023` (`coding-loop/FR-796`'s one rerun of a seat output), `lagrange@4c48c58f6:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2783` (the harness ask text), `lagrange@4c48c58f6:packages/lagrange_loop/lib/lagrange/loop/store/announce.ex:26` (every park writes the ask row).
