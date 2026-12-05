## Context

A run takes one change's open tasks in order in a slot worktree on branch `loop/<change>/<id>`. After each turn `checked/7` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2888`) runs the gate in the worktree through `gated/4` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2531`), which may yield to a heavy run (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:293`) or wait on load (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2562`, up to 60 min), then judges the task. Before the first task `start_check/2` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2313`) runs the same gate on the base tree.

## Evidence

- MEASURED 2026-12-04 on 217, events of the last 24 h: per-task precommit 107 green (45,453 s), 33 red_agent (27,545 s), 46 capped (171 s); start check 61 runs (17,057 s), 21 reused. Review `docs/harvest/async-checks-review-2026-12-04.md`, sections 1 to 3.
- Timeline of loop `dc460ede`: idle 6,939 s of 10,999 s, of which per-task precommits 2,591 s and start checks 941 s.

## Decisions

### D1. The verdict is keyed by the task commit

The check reads the commit's tree, so a verdict holds for that commit whatever slot or host ran it. The loop pushes the branch before the next task starts, so the check host can fetch the commit and no work exists only in a slot.

### D2. Fix forward, then revert

A red verdict arriving while the change still runs becomes the next task of that change. A red verdict arriving after the change's last task becomes a fix task the watch starts like any open task. Two red fixes in a row revert the task commit with `git revert` on the loop branch and reopen the task, so the branch is green-able without rewriting history.

### D3. A change lands only on green verdicts

Every task commit of a change must have a green verdict, or a later green verdict on a descendant commit, before the change enters the train. That keeps main's guarantee while no slot waits.

## Risks

- A later task built on a red commit may need rework; the fix task carries the findings and the diff since.
- More check runs per change when tasks are small; `make-the-check-host-judge-each-tree-once` answers a repeated tree from its log.

## Open Questions

- Whether a coder still in the same change's session should see a red verdict mid-turn. Recommended: no, it arrives as the next task.
