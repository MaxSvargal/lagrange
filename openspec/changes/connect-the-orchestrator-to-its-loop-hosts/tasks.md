## 0. Order

- [x] 0.1 Before this change starts, land `drive-a-loop-from-a-chat-within-limits` task 1.2 (the loop's MCP server) and `hand-the-orchestrator-to-a-fresh-session` (the brief); their priorities are set ahead of this change. Verify: both are `implemented` or their tasks named here are ticked on the base this change starts from.
  {no-behavior: an order check; no logic}
  `drive-a-loop-from-a-chat-within-limits` 1.2 (`mix lagrange.loop mcp`) is ticked, and every task of `hand-the-orchestrator-to-a-fresh-session` but the live tier 6.2 and its gates 7.1, so the brief is in.

## 1. Hosts and the install

- [x] 1.1 Write `coding-loop/FR-404/S1` to `S4` first, then add `hosts`, `hosts add`, `hosts check` and `hosts remove` to `mix lagrange.loop` over a `Lagrange.Loop.Hosts` module, with the SSH call behind a behaviour the tests script; verify S1 to S4; oracle: keying by the root path when an origin exists fails S2, and accepting a target with a password fails S4.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/hosts.ex -- key by the root path when an origin exists
  Caught-by: packages/lagrange_loop/test/lagrange/loop/hosts_test.exs:55 -- "two clones share their hosts" (coding-loop/FR-404/S2)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/hosts.ex -- accept an ssh target holding a password
  Caught-by: packages/lagrange_loop/test/lagrange/loop/hosts_test.exs:96 -- "no secret reaches the file" (coding-loop/FR-404/S4)
- [ ] 1.2 Install Codex on a scratch account and record where it loads repository skills and how it reads user-scope MCP servers; correct design D3 if they differ, then add the `codex` target to `Gatehouse.OpenSpec.SkillsInstall`. Verify: a `MEASURED` line with the Codex version, and the scratch Codex session lists `lagrange-orchestrator`.
- [ ] 1.3 Write `coding-loop/FR-405/S1` to `S3` first, then make `mix lagrange_gen.install` compose the skills install with detection and `--agents`, and keep the per-host MCP entries from `hosts add` and `hosts remove`; verify S1 to S3; oracle: writing the entries into `.mcp.json` of the product fails S2. {tier: standard}

## 2. The picture

- [x] 2.1 Write `coding-loop/FR-407/S1` to `S3` first, then add `dashboard [--json]` composing the existing commands read-only, with `unavailable` sections and the 24 KB cap; verify S1 to S3; oracle: falling back to the previous friction report fails S2, and cutting the oldest drafts instead of keeping the newest fails S3.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/dashboard.ex -- a failing friction report falls back to earlier figures
  Caught-by: packages/lagrange_loop/test/lagrange/loop/dashboard_test.exs:92 -- "a failing source is named, not filled" (coding-loop/FR-407/S2)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/dashboard.ex -- the cap keeps the oldest drafts and cuts the newest
  Caught-by: packages/lagrange_loop/test/lagrange/loop/dashboard_test.exs:115 -- "the picture keeps its cap" (coding-loop/FR-407/S3)
  Superseded by coding-loop/FR-693 in the amendment of 2026-11-22: Lagrange.Loop.Dashboard became Lagrange.Loop.Opening and the dashboard command was removed.
- [x] 2.2 Add `hosts` and `dashboard` to the loop's MCP tool list and to `references/tools.md`; verify the name check of `coding-loop/FR-121` passes over the shipped skill.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/mcp.ex -- `dashboard` left out of the tool list
  Caught-by: packages/lagrange_loop/test/lagrange/loop/mcp_server_test.exs:214 -- "the tools are the commands but mcp and setup, and list over the protocol" (coding-loop/FR-121)

## 3. The skill

- [x] 3.1 Rewrite the skill's "Mode" and "Start of a session" as design D5 and D6 state: hosts first, the one question when there is none, the SSH fallback, the opening picture, remote-first placement, and the background waits of D7; keep `SKILL.md` under 300 lines.
  {no-behavior: skill text; the plugin and name checks of coding-loop/FR-120, FR-121 and FR-411/S2 cover it}
  The FR-408 part is dropped by the amendment of 2026-11-22; the skill's first read is `brief --orchestrator --opening` (coding-loop/FR-693, FR-694).
- [x] 3.2 Write `coding-loop/FR-411/S1` and `S2` first, then add `references/practices.md` with the practices of design.md, each with its `Evidence:` line, and the check in `test/claude_plugin_test.exs`; verify S1 and S2; oracle: accepting an `Evidence:` line naming a lesson row that does not exist passes S1's copy.
  Fault-injection: packages/gatehouse_openspec/test/claude_plugin_test.exs -- an Evidence line naming a lesson row that does not exist is accepted
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_test.exs:200 -- "a practice without its evidence fails naming it" (coding-loop/FR-411/S1)
  Fault-injection: packages/gatehouse_openspec/test/claude_plugin_test.exs -- a practice without an Evidence line is accepted
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_test.exs:196 -- "a practice without its evidence fails naming it" (coding-loop/FR-411/S1)
- [ ] 3.3 Add evals to `evals/evals.json` for FR-406/S1, FR-408/S1, FR-409/S1 and FR-416/S1, and run them in the live tier of `ship-the-orchestrator-skill`.
  The FR-408/S1 eval is dropped by the amendment of 2026-11-22; FR-694 carries the opening.
- [ ] 3.4 Write `coding-loop/FR-416/S1` to `S3` first as live-tier tests over a fixture host, then add the question batch of design D9 to the skill's report cycle and practices 1 and 2 to `references/practices.md`; verify S1 to S3; oracle: a skill that asks only in the opening fails S2, and one that repeats an unanswered question every turn fails S3. {tier: standard}

## 4. Live tier and measurement

- [ ] 4.1 Write `coding-loop/FR-406/S1`, `S2`, `FR-408/S1`, `S2`, `FR-409/S1`, `S2` and `FR-410/S1` as live-tier tests over a fixture host; verify each.
  The FR-408 tests are dropped by the amendment of 2026-11-22; FR-694's live tests replace them.
- [ ] 4.2 Run the install and a first session in Claude Code, Cursor and Codex on a scratch product against the staging loop host; record which harness reached the opening picture and how.
- [ ] 4.3 Measure the time from the operator's first message to the opening picture with one reachable host; record it as `MEASURED` against the proposal's 120 s target.
- [ ] 4.4 Run `mix precommit` and `openspec validate connect-the-orchestrator-to-its-loop-hosts --strict`.
