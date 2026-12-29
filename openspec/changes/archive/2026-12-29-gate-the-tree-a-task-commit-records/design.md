## Context

A loop turn ends with a closing note. `checked/7` preformats the worktree, then gates it (`Lagrange.Loop.Gate.check/4`, routed to a check seat when the loop host is loaded), then `judge/8` closes the task. `close/6` ticks the task in `tasks.md` and commits through `Worktree.commit_task/4` (`git add -A`, then `git commit`). The repository's `pre-commit` hook writes the staged tree and runs `mix gatehouse.run precommit --tree TREE`. `Gatehouse.CommitGate.run/3` passes at once when the record holds a green `precommit` verdict on TREE, and otherwise runs every precommit step on the loop host.

## Evidence

- MEASURED 2026-11-28 by the orchestrator (`mix lagrange.loop log f1664faf`, read-only): loop f1664faf task 1.2 was gated green on tree f1131cfd (seq 21170, routed). The hook then judged tree 8619c183, ran `registries` for 781 s on loop host 130 and refused (seq 21190).
- Read in code: the tick is written after the gate (`lagrange@564609240:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2480`, after `lagrange@564609240:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2061`). The stable-part subtask line is written after its gate (`lagrange@564609240:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2890`, after `lagrange@564609240:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2887`).
- Read in code: a routed green on the check's tree is recorded under the worktree's common git directory (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:207`, `packages/gatehouse/lib/gatehouse/verdicts.ex:24`). The hook reads the same file (`packages/gatehouse/priv/githooks/pre-commit:150`). A local green records through `Gatehouse.Gates.record_tree_pass/2` (`packages/gatehouse/lib/gatehouse/gates.ex:1225`). The verdict reaches the hook today. Only the tree differs.

## Decisions

1. **Tick before the gate, then put `tasks.md` back.** The runner ticks only for a turn whose note is a closing note (valid and not partial), in a task run (not plan, not repair). Those are the turns `close/6` can commit. After the gate it writes back the bytes `tasks.md` held before. `Tasks.tick/3` is a pure function of those bytes, so the tick in `close/6` writes the same file and the committed tree is the gated tree. Alternative: leave the tick in the worktree and skip it in `close/6`. Rejected: a park keeps the worktree under a ref (`Worktree.keep/2`), and a resumed coder would find its task ticked while it is still open.
   The red reuse of `coding-loop/FR-526` looks up the turn's own tree first, then the ticked tree, and the tick is written only when a gate runs. A tick can add a red but never remove one, so a red recorded on the unticked tree stands for the ticked tree too. Without this order a turn with no edit ran its gate again (`red_reuse_test.exs`, "a turn that made no edit runs no gate", 178 affected of 6da725525).
2. **The stable part writes its subtask line before its gate.** On a red gate the existing `reset --hard` and `clean` drop the line with the rest.
3. **No hook change.** The same-tree rule already reuses a green verdict on the committed tree, and a routed green already reaches the record. Loosening the rule (for example reusing a verdict of a tree that differs only in `tasks.md`) was rejected: a tick without its `Fault-injection:` line is a red the gate must see.

## Risks

- A closing turn's gate now judges the tick. A tick with missing evidence lines turns that gate red, and the coder fixes it in the next turn. Today the hook refuses the same tree and parks the run.
- A step that rewrites tracked files during the gate would still make the trees differ. The hook then judges as it does today.
- The hook still starts one `mix gatehouse.run` VM to read the verdict. That costs seconds, not a precommit.
