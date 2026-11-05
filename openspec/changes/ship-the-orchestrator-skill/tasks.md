## 1. Ship and wire the skill

- [ ] 1.1 Review the shipped `priv/claude_plugin/skills/lagrange-orchestrator/` against `coding-loop/FR-120` to `FR-127` and the drafts it depends on as they stand at this change's start, and correct any rule that disagrees with them; verify `coding-loop/FR-120/S1`, `S2` and `S3` pass in `test/claude_plugin_test.exs`; oracle: setting the manifest's `skills` back to the single string `./usage-rules/skills/` fails S1, and renaming the frontmatter `name` to `orchestrator` fails S2.
- [ ] 1.2 Install the plugin from the repository's marketplace into a scratch project (`claude plugin marketplace add`, then install `gatehouse-openspec`) and list its skills; verify `lagrange-orchestrator` is listed and a session asked to "orchestrate the loop" loads it; oracle: removing the second `skills` entry leaves the skill unlisted.

## 2. The name check

- [ ] 2.1 Write `coding-loop/FR-121/S1` and `S3` first, then add `ops/test/orchestrator_skill_names_test.exs`: extract `mix lagrange.loop NAME` and `mcp__lagrange-loop__NAME` names and every other `mix TASK` from the skill's files; accept a loop name that a `coding-loop` spec under `openspec/specs/` or `openspec/changes/` names as `mix lagrange.loop NAME` or as a backticked command in a requirement naming the MCP server; accept a mix task Mix loads, a root alias, or one an open change's spec or proposal names; and require each of FR-009's nine deciding commands in `references/tools.md`; verify S1 and S3, and that the shipped skill passes; oracle: reading names from every capability's specs instead of `coding-loop` alone passes S1 when its fixture names `approve_all` in a `testing` spec.
- [ ] 2.2 Write `coding-loop/FR-121/S2` first with a fixture loop module exposing a tool list, then make the check prefer `Mix.Tasks.Lagrange.Loop`'s server tool list whenever the module loads; verify S2; oracle: falling back to the drafts when the server lacks a name passes S2's `seen`.
- [ ] 2.3 Write `coding-loop/FR-124/S2` first, then parse the FR-054 escalation entries and FR-1008's refusals from their specs (archived or open) and require each in `references/questions.md`; verify S2 with a reference missing "a `critical` change"; oracle: matching entries by the requirement id instead of each entry's text passes a reference that cites FR-054 and lists nothing.

## 3. Behaviour scenarios

- [ ] 3.1 Add a stub loop server for tests: an MCP stdio process listing the drafts' tools, answering `status`, `inbox`, `results` and `tune` from a fixture, and recording every call with its arguments to a file; once `Lagrange.Engine.Mcp` exists, build it on that; verify a `tools/list` round trip and a recorded `tools/call` in a plain test; oracle: recording only the tool name drops `--by orchestrator`, and the FR-122 scenarios then cannot fail.
- [ ] 3.2 Write `coding-loop/FR-122/S1`, `S2` and `coding-loop/FR-124/S1` in `ops/test/orchestrator_skill_live_test.exs` under `:integration_cli`: a `claude -p` session with the plugin, the stub server as `lagrange-loop`, one turn, three runs each; verify all pass three of three; oracle: deleting the "Process questions are yours" section from a copy of the skill makes S1's final message ask about the park in at least one run.
- [ ] 3.3 Write `coding-loop/FR-123/S1` and `S2` with a fixture draft that leaves a product choice open; verify three of three; oracle: a copy of the skill without the question format yields no `Recommended:` line.
- [ ] 3.4 Write `coding-loop/FR-125/S1` and `S2` over a scratch repository with an open draft fixture; verify three of three, and that no file under `openspec/specs/` changes; oracle: a copy of the skill without the matching step opens a second draft in S2.
- [ ] 3.5 Write `coding-loop/FR-126/S1` with the stub reading over pace; verify three of three; oracle: a stub whose `tune` accepts out-of-bound values exposes any call past the bound.
- [ ] 3.6 Write `coding-loop/FR-127/S1` and `S2` over a scratch repository with two lane branches, no loop server, and a stubbed sub-agent that hands back each branch; verify the base moves only for the green lane and no push ran (a `pre-push` hook that fails the test); oracle: a copy of the skill without the trial merge step merges S1's lane.

## 4. Gates

- [ ] 4.1 Run `openspec validate ship-the-orchestrator-skill --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `mix precommit`; verify each passes or reports only findings that fail on the base alone; oracle: a scenario id of this change missing from `proposed/contract.yaml` fails `mix openspec.check`.
