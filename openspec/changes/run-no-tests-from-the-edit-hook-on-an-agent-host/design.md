## Context

The hook is `PostToolUse` on Edit and Write. It finds the nearest `mix.exs`, exports the deps and build paths of the checkout's stamp and runs `mix test FILE` (`packages/gatehouse_openspec/priv/claude_plugin/scripts/scoped-tests.sh:40`). It is of failure policy `open` under `verification/FR-1332`.

## Decisions

- **D1. Role first, load second.** A host declared an agent host never runs tests; any host over its load ceiling skips. A developer's own laptop stays as today.
- **D2. Skip is a line, not silence.** The handler prints one line to the agent naming the rule and how to run the file on the check host, so the edit does not look green by default.
- **D3. Route only when asked.** Sending the file to 178 on each edit costs a gate seat; the default is skip, the route is a setting.

## Evidence

- `~/lanes/gatecost-1126.md` F4(1): the hook ran `mix test FILE` on 130 after one Edit and one Write of test files, "stopped at a compile error" on the second, load about 30; recommendation "the hook skip when the host's load is over its ceiling".
- Lane rs12f-1126 report, 2026-11-27: the hook ran `mix test` on 130 after test-file edits of the lane and its subagents.
- `packages/gatehouse_openspec/priv/claude_plugin/scripts/scoped-tests.sh:40` has no load or role test.
- Lane lgroute-1128, 2026-11-28 (`~/lanes/lgroute-1128.md`, Open items 5, risk text D5, taken into this draft): the hook ran `mix` on 130 in an unseeded worktree and failed on the missing `deps/`: PostToolUse `scoped-tests.sh` on every edit, and PreToolUse `precommit.sh` refused the first `git commit`. Output of both: `Unchecked dependencies for environment dev: ... ** (Mix) Can't continue due to errors on dependencies`. The hook fails closed on a worktree whose lock differs from `lagrange-base`'s (`mix.lock` differed from main's at byte 30, line 2, so no `cp -a` seed was possible). The lane's six commits were made by one-command subagents before the rule against that existed, which the platform now forbids as bypassing the hook.
- The same run line in `packages/gatehouse_openspec/priv/claude_plugin/scripts/precommit.sh:82` (`mix gatehouse.step "$step"` in the worktree on the agent host) is the PreToolUse half of the text: this draft's `verification/FR-1577` covers `scoped-tests.sh` only. Task 1.x of this draft keeps to the scoped-tests handler; the precommit handler's run on 130 and its fail-closed refusal on an unseeded worktree are not covered and need either a seeded worktree per lock (the text's first remedy) or the same routing to the check host. Not decided here: the approving person chooses. `name-the-failed-steps-in-a-refused-commit-ask` and `reuse-the-runners-gate-for-the-tree-a-task-commits` (lane/hookdrafts-1128, lane/hookdrafts4-1128) are about the runner's ask and the runner's gate, not the plugin hooks of an agent session, and do not match.

## Risks / Trade-offs

- [An agent loses the immediate red on an edit] -> the lane recipe runs focused tests on the check host; the loss is the point of the rule.
