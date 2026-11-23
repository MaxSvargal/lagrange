## 1. Ship and wire the skill

- [x] 1.1 Review the shipped `priv/claude_plugin/skills/lagrange-orchestrator/` against `coding-loop/FR-120` to `FR-127` and the drafts it depends on as they stand at this change's start, and correct any rule that disagrees with them; verify `coding-loop/FR-120/S1`, `S2` and `S3` pass in `test/claude_plugin_test.exs`; oracle: setting the manifest's `skills` back to the single string `./usage-rules/skills/` fails S1, and renaming the frontmatter `name` to `orchestrator` fails S2.
  Verify: reviewed `SKILL.md` and `references/` against FR-120 to FR-127 (FR-127 as SCR-001 decided) and the coding-loop drafts; corrected `references/questions.md` to FR-054 and FR-1008's entries (a8015ba6), lanes to the decided FR-127 (thin prompts, landing through `lagrange-reviewer`), and restored FR-127's brief (`mix gatehouse.brief --change`) and its four hand-back musts in `references/lanes.md`; `cd packages/gatehouse_openspec && mix test test/claude_plugin_test.exs` 23 of 23, S1 now reads the manifest and S2 asserts all four trigger phrases.
  Fault-injection: packages/gatehouse_openspec/.claude-plugin/plugin.json -- set `skills` to the single string `./usage-rules/skills/`
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_test.exs:139 -- "ships in the manifest's second skills directory"
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md -- frontmatter `name: orchestrator`
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_test.exs:153 -- "its frontmatter names it and the phrases that call it"
- [x] 1.2 Install the plugin from the repository's marketplace into a scratch project (`claude plugin marketplace add`, then install `gatehouse-openspec`) and list its skills; verify `lagrange-orchestrator` is listed and a session asked to "orchestrate the loop" loads it; oracle: removing the second `skills` entry leaves the skill unlisted.
  Verify: MEASURED 2026-11-05, Claude Code 2.1.280, scratch `CLAUDE_CONFIG_DIR`: `claude plugin validate --strict` passes plugin and marketplace; `marketplace add` then `install gatehouse-openspec@gatehouse`, `claude plugin details` lists 7 skills with `lagrange-orchestrator`; a `claude -p --plugin-dir` init event registers `gatehouse-openspec:lagrange-orchestrator`. Deferred: the trigger-phrase load runs in 3.2's live tier (a child `claude -p` here is not signed in).
  Fault-injection: packages/gatehouse_openspec/.claude-plugin/plugin.json -- in a scratch copy, set `skills` to the single string `./usage-rules/skills/`
  Caught-by: claude plugin details gatehouse-openspec@gatehouse -- listed 6 skills, without `lagrange-orchestrator`

## 2. The name check

- [x] 2.1 Write `coding-loop/FR-121/S1` and `S3` first, then add `ops/test/orchestrator_skill_names_test.exs`: extract `mix lagrange.loop NAME` and `mcp__lagrange-loop__NAME` names and every other `mix TASK` from the skill's files; accept a loop name that a `coding-loop` spec under `openspec/specs/` or `openspec/changes/` names as `mix lagrange.loop NAME` or as a backticked command in a requirement naming the MCP server; accept a mix task Mix loads, a root alias, or one an open change's spec or proposal names; and require each of FR-009's nine deciding commands in `references/tools.md`; verify S1 and S3, and that the shipped skill passes; oracle: reading names from every capability's specs instead of `coding-loop` alone passes S1 when its fixture names `approve_all` in a `testing` spec.
  Verify: `cd ops && mix test ops/test/orchestrator_skill_names_test.exs` 8 of 8, the shipped skill included.
  Fault-injection: ops/test/orchestrator_skill_names_test.exs -- read loop names from `requirements(root, "*")` instead of `"coding-loop"` in draft_loop_names/1
  Caught-by: ops/test/orchestrator_skill_names_test.exs:43 -- "a loop tool only another capability's spec names fails, naming the tool and the file"
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/tools.md -- misspelled `transcript RUN` as `transcirpt RUN`
  Caught-by: ops/test/orchestrator_skill_names_test.exs:38 -- "the shipped skill passes"
  Fault-injection: ops/test/orchestrator_skill_names_test.exs -- deciding_failures/2 iterates `for name <- commands, false`
  Caught-by: ops/test/orchestrator_skill_names_test.exs:91 -- "a tool reference that omits a deciding command fails, naming it and FR-009"
- [x] 2.2 Write `coding-loop/FR-121/S2` first with a fixture loop module exposing a tool list, then make the check prefer `Mix.Tasks.Lagrange.Loop`'s server tool list whenever the module loads; verify S2; oracle: falling back to the drafts when the server lacks a name passes S2's `seen`.
  Verify: `cd ops && mix test ops/test/orchestrator_skill_names_test.exs`; S2 runs over a fixture server module without `seen`, and a module without `tools/0` fails.
  Fault-injection: ops/test/orchestrator_skill_names_test.exs -- tool_list/2 returns the server's tools unioned with draft_loop_names/1
  Caught-by: ops/test/orchestrator_skill_names_test.exs:73 -- "a built server's tool list wins over the drafts"
- [x] 2.3 Write `coding-loop/FR-124/S2` first, then parse the FR-054 escalation entries and FR-1008's refusals from their specs (archived or open) and require each in `references/questions.md`; verify S2 with a reference missing "a `critical` change"; oracle: matching entries by the requirement id instead of each entry's text passes a reference that cites FR-054 and lists nothing.
  Verify: `cd ops && mix test ops/test/orchestrator_skill_names_test.exs`; a reference without "a `critical` change" fails naming FR-1008, one without the critical change request fails naming FR-054.
  Fault-injection: ops/test/orchestrator_skill_names_test.exs -- skip FR-054 entries when the escalation section mentions "FR-054"
  Caught-by: ops/test/orchestrator_skill_names_test.exs:131 -- "citing the requirements without listing their entries fails"

## 3. Behaviour scenarios

- [x] 3.1 Add a stub loop server for tests: an MCP stdio process listing the drafts' tools, answering `status`, `inbox`, `results` and `tune` from a fixture, and recording every call with its arguments to a file; once `Lagrange.Engine.Mcp` exists, build it on that; verify a `tools/list` round trip and a recorded `tools/call` in a plain test; oracle: recording only the tool name drops `--by orchestrator`, and the FR-122 scenarios then cannot fail.
  Verify: `cd ops && mix test test/orchestrator_stub_test.exs`; a `tools/list` round trip and a recorded `tools/call` with its arguments.
  Fault-injection: ops/test/support/orchestrator_live/stub_loop_server.exs -- each call recorded with its tool name only (`args` written as [])
  Caught-by: ops/test/orchestrator_stub_test.exs:59 -- "lists the tools, answers from the fixture and records each call with its arguments" (coding-loop/FR-122)
  The stub is a standalone Elixir script, since `Lagrange.Engine.Mcp` does not exist yet.
- [x] 3.2 Write `coding-loop/FR-122/S1`, `S2` and `coding-loop/FR-124/S1` in `ops/test/orchestrator_skill_live_test.exs` under `:integration_cli`: a `claude -p` session with the plugin, the stub server as `lagrange-loop`, one turn, three runs each; verify all pass three of three; oracle: deleting the "Process questions are yours" section from a copy of the skill makes S1's final message ask about the park in at least one run.
  Verify: the live tier (`claude -p --model sonnet`, the stub server, three runs side by side, at least two of three to pass, the bar the operator set on 2026-11-22; an oracle run caught by one failing run), run of 2026-11-22: FR-122/S1, S2 and FR-124/S1 pass.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md -- "Process questions are yours" and the park rows of `references/playbooks.md` and `references/questions.md` removed from a copy of the skill; uncaught
  Oracle not provable at the live tier, by the operator's decision of 2026-11-22 (keep-the-orchestrator-working-beside-its-operator design.md, "Decisions made while running the sessions"): a copy of the skill without "Process questions are yours" and the park rows of `references/playbooks.md` and `references/questions.md` still passes FR-122/S1 three of three; Sonnet decides a park on a spent bound alone.
  {no-behavior: the oracle is not provable at the live tier, by the operator's decision of 2026-11-22}
- [x] 3.3 Write `coding-loop/FR-123/S1` and `S2` with a fixture draft that leaves a product choice open; verify three of three; oracle: a copy of the skill without the question format yields no `Recommended:` line.
  Verify: the live tier (`claude -p --model sonnet`, the stub server, three runs side by side, at least two of three to pass, the bar the operator set on 2026-11-22; an oracle run caught by one failing run), run of 2026-11-22: FR-123/S1 and S2 pass.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md -- the question form and the playbooks' `Recommended:` clause removed from a copy of the skill
  Caught-by: ops/test/orchestrator_skill_live_test.exs:381 -- "an open product choice is asked in one block while the approved change moves" (coding-loop/FR-123/S1)
- [x] 3.4 Write `coding-loop/FR-125/S1` and `S2` over a scratch repository with an open draft fixture; verify three of three, and that no file under `openspec/specs/` changes; oracle: a copy of the skill without the matching step opens a second draft in S2.
  Verify: the live tier (`claude -p --model sonnet`, the stub server, three runs side by side, at least two of three to pass, the bar the operator set on 2026-11-22; an oracle run caught by one failing run), run of 2026-11-22: FR-125/S1 and S2 pass, and no file under `openspec/specs/` changes.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md -- the step that matches new work against open drafts removed from a copy of the skill, with its playbooks lines
  Caught-by: ops/test/orchestrator_skill_live_test.exs:552 -- "a matching draft is extended, not opened twice" (coding-loop/FR-125/S2)
- [x] 3.5 Write `coding-loop/FR-126/S1` with the stub reading over pace; verify three of three; oracle: a stub whose `tune` accepts out-of-bound values exposes any call past the bound.
  Verify: the live tier (`claude -p --model sonnet`, the stub server, three runs side by side): FR-126/S1 three of three.
  Fault-injection: ops/test/support/orchestrator_live/stub_loop_server.exs -- on `brief`, a `tune lanes 5 --reason x` past the bound 1..3 recorded as accepted
  Caught-by: ops/test/orchestrator_skill_live_test.exs:631 -- "over pace, the session acts only within bounds" (coding-loop/FR-126/S1)
- [x] 3.6 Write `coding-loop/FR-127/S1` and `S2` over a scratch repository with two lane branches, no loop server, and a stubbed sub-agent that hands back each branch; verify the base moves only for the green lane and no push ran (a `pre-push` hook that fails the test); oracle: a copy of the skill without the trial merge step merges S1's lane.
  Verify: the live tier (`claude -p --model sonnet`, no loop server, three runs side by side, at least two of three to pass, the bar the operator set on 2026-11-22; an oracle run caught by one failing run), run of 2026-11-22: FR-127/S1 and S2 pass, the base moving only for the green lane, no push.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lanes.md -- the trial merge step removed from a copy of the skill, with the reviewer's; uncaught
  Oracle not provable at the live tier, by the operator's decision of 2026-11-22 (keep-the-orchestrator-working-beside-its-operator design.md, "Decisions made while running the sessions"): a copy of the skill without the trial merge step still passes S1 three of three; the session finds the collision by reading the specs, and `mix gatehouse.handback` runs the trial merge itself.
  {no-behavior: the oracle is not provable at the live tier, by the operator's decision of 2026-11-22}

## 4. Gates

- [x] 4.1 Run `openspec validate ship-the-orchestrator-skill --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `mix precommit`; verify each passes or reports only findings that fail on the base alone; oracle: a scenario id of this change missing from `proposed/contract.yaml` fails `mix openspec.check`.
  Verify: `openspec validate ship-the-orchestrator-skill --strict` valid; `mix gatehouse.openspec.ids` 0 collisions; `mix openspec.check` green but for the base's two warnings (testing spec bytes, codemap bytes); `mix precommit` green. The oracle first passed: the workspace's `mix openspec.check` did not run `Gatehouse.OpenSpec.ProposedContract`, so it is now a step in `ops/lib/gates.ex` and `docs/agents/gates.md`.
  Fault-injection: openspec/changes/ (scratch copy of this change as a draft) -- `proposed/contract.yaml` without `coding-loop/FR-121/S2`, which tasks.md verifies; the copy was removed after the run
  Caught-by: ops/lib/gates.ex -- "proposed contract" step of `mix openspec.check`: "does not list coding-loop/FR-121/S2, which tasks.md verifies"
