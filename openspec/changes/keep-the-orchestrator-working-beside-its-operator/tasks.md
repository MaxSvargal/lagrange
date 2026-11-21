## 0. Order and amendment

- [ ] 0.1 Once this change is approved, append an `## Amendment` to `connect-the-orchestrator-to-its-loop-hosts`'s proposal that drops `coding-loop/FR-407` and `coding-loop/FR-408` with their scenarios and contract entries, drops its task 2.1 and the FR-408 parts of tasks 3.1, 3.3 and 4.1, and adds this change to its `depends_on`. Verify: `openspec validate connect-the-orchestrator-to-its-loop-hosts --strict` and `mix openspec.check` pass, and no requirement id is defined twice.
- [ ] 0.2 Before task 2.1, `hand-the-orchestrator-to-a-fresh-session` is `implemented`. Verify: its tasks are ticked on the base this change starts from.

## 1. The opening block

- [ ] 1.1 Write `coding-loop/FR-693/S1` to `S3` first, then add `--opening` to `brief --orchestrator` and to the MCP tool `brief`, composing the existing commands read-only after the `state-hash:` line, with `unavailable` sections and the 24 KB cap; verify S1 to S3; oracle: a block inside the hashed body fails S1, and falling back to an earlier friction report fails S2.
- [ ] 1.2 Write `coding-loop/FR-699/S1` first, then add the `questions` section: inbox items for a person, SCRs with no decision, `## Open Questions` bullets of draft, approved and in-progress designs, minus those with a `question:` decision; verify S1; oracle: keying by line number instead of text fails S1 after a line is inserted above the bullet.
- [ ] 1.3 Add the `unfinished` section of `coding-loop/FR-697` from `roadmap` order, unmerged branches older than 2 days and parked runs; verify with the fixture of FR-697/S1.

## 2. The skill

- [ ] 2.1 Rewrite "Start of a session" to `brief --orchestrator --opening` and the two shapes of `coding-loop/FR-694`, the local opening of `coding-loop/FR-695`, and the what-next ending of `coding-loop/FR-697`; keep `SKILL.md` under 300 lines.
- [ ] 2.2 Write `coding-loop/FR-696/S1` first in `test/claude_plugin_test.exs`, then add `references/operator.md`; verify S1; oracle: a card missing `resume --scr` fails S1.
- [ ] 2.3 Add the message classes and the new-work path of `coding-loop/FR-698` to `SKILL.md` and `references/playbooks.md`, with the intake branch for a product's platform need.
- [ ] 2.4 Add the never-idle cycle of `coding-loop/FR-700` and the records of `coding-loop/FR-701` (lesson rows, drafts, memory for preferences only) to the cycle and the proactive pass.

## 3. Delegation

- [ ] 3.1 Write `coding-loop/FR-702/S1` and `S2` first, then add `ledger repeats` with `delegate_after:` in `Lagrange.Loop.Config` and the MCP form; verify S1 and S2; oracle: grouping by command alone fails S2, since person relays and orchestrator decisions then share a shape.
- [ ] 3.2 Add the delegation step to the proactive pass, matching an open delegation draft before writing one.

## 4. Addresses

- [ ] 4.1 After `connect-the-orchestrator-to-its-loop-hosts` task 1.1, write `coding-loop/FR-703/S1` and `S2` first, then resolve `handback: [host:]` and `loop: [staging: [host:]]` through the hosts file and add the check to `mix openspec.check`; replace `./.gatehouse.exs:229`'s address with a host name; verify S1 and S2.

## 5. The first message

- [ ] 5.1 Write `coding-loop/FR-704/S2` first, then make `session-start.sh` start the background `--opening` run for orchestrator sessions only; verify S2; oracle: a hook that checks only the agent and not `LAGRANGE_ROLE` fails a Codex session in task 6.2.
- [ ] 5.2 Add the plugin's `agents/lagrange-orchestrator.md`, which loads the skill and nothing else; check that the plugin manifest loads it in Claude Code, and record how Codex and Cursor start the skill instead.

## 6. Live tier and measurement

- [ ] 6.1 Write `coding-loop/FR-694/S1` to `S3`, `FR-695/S1`, `FR-697/S1`, `FR-698/S1`, `S2`, `FR-699/S2`, `FR-700/S1`, `FR-701/S1` and `FR-704/S1` as live-tier tests in `ops/test/orchestrator_skill_live_test.exs` over a fixture host; verify each.
- [ ] 6.2 Run a first and a returning session in Claude Code, Cursor and Codex on a scratch product; record which reached each opening shape.
- [ ] 6.3 Measure the time from the first message to the opening with the prepared file and one reachable host; record it as `MEASURED` against the 30 s target.
- [ ] 6.4 Run `mix precommit`, `mix openspec.check` and `openspec validate keep-the-orchestrator-working-beside-its-operator --strict`.
