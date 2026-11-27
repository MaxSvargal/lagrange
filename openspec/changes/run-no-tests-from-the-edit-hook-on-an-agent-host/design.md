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

## Risks / Trade-offs

- [An agent loses the immediate red on an edit] -> the lane recipe runs focused tests on the check host; the loss is the point of the rule.
