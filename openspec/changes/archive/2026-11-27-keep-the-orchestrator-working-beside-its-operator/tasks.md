## 0. Order and amendment

- [x] 0.1 Once this change is approved, append an `## Amendment` to `connect-the-orchestrator-to-its-loop-hosts`'s proposal that drops `coding-loop/FR-407` and `coding-loop/FR-408` with their scenarios and contract entries, drops its task 2.1 and the FR-408 parts of tasks 3.1, 3.3 and 4.1, and adds this change to its `depends_on`. Verify: `openspec validate connect-the-orchestrator-to-its-loop-hosts --strict` and `mix openspec.check` pass, and no requirement id is defined twice.
  {no-behavior: the amendment edits the connect change's proposal, spec delta, proposed contract and depends_on; openspec validate --strict and mix openspec.check pass}
  Task 2.1 of the connect change stays ticked with a note: its module became Lagrange.Loop.Opening, since the task ledger keeps every task.
- [x] 0.2 Before task 2.1, `hand-the-orchestrator-to-a-fresh-session` is `implemented`. Verify: its tasks are ticked on the base this change starts from.
  Verify: 2026-11-22, every task of `hand-the-orchestrator-to-a-fresh-session` ticked at commit de1f7bf74 and after its 6.2.
  {no-behavior: an ordering check; no code}

## 1. The opening block

- [x] 1.1 Write `coding-loop/FR-693/S1` to `S3` first, then add `--opening` to `brief --orchestrator` and to the MCP tool `brief`, composing the existing commands read-only after the `state-hash:` line, with `unavailable` sections and the 24 KB cap; verify S1 to S3; oracle: a block inside the hashed body fails S1, and falling back to an earlier friction report fails S2.
  Fault-injection: packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex -- the opening block written inside the hashed body
  Caught-by: packages/lagrange_loop/test/lagrange/loop/opening_test.exs:95 -- "the brief stays the start and gains the block" (coding-loop/FR-693/S1)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/opening.ex -- a failed friction report replaced by an earlier report's causes
  Caught-by: packages/lagrange_loop/test/lagrange/loop/opening_test.exs:129 -- "a failing source is named, not filled" (coding-loop/FR-693/S2)
- [x] 1.2 Write `coding-loop/FR-699/S1` first, then add the `questions` section: inbox items for a person, SCRs with no decision, `## Open Questions` bullets of draft, approved and in-progress designs, minus those with a `question:` decision; verify S1; oracle: keying by line number instead of text fails S1 after a line is inserted above the bullet.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/opening.ex -- the question key built from the bullet's line number instead of its text
  Caught-by: packages/lagrange_loop/test/lagrange/loop/opening_test.exs:188 -- "an answered question is not asked again" (coding-loop/FR-699/S1)
- [x] 1.3 Add the `unfinished` section of `coding-loop/FR-697` from `roadmap` order, unmerged branches older than 2 days and parked runs; verify with the fixture of FR-697/S1.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/opening.ex -- an unmerged branch counted stale only after 5 days instead of 2
  Caught-by: packages/lagrange_loop/test/lagrange/loop/opening_test.exs:216 -- "unfinished work comes in roadmap order with stale branches" (coding-loop/FR-697)

## 2. The skill

- [x] 2.1 Rewrite "Start of a session" to `brief --orchestrator --opening` and the two shapes of `coding-loop/FR-694`, the local opening of `coding-loop/FR-695`, and the what-next ending of `coding-loop/FR-697`; keep `SKILL.md` under 300 lines.
  {no-behavior: skill text; step 4 of "Start of a session" points at references/opening.md, which holds the introduction and returning shapes chosen by `log --person NAME`, the local-only opening and the Add, Finish, Decide ending; SKILL.md is 297 lines; the live checks are FR-694, FR-695 and FR-697 in task 6.1}
- [x] 2.2 Write `coding-loop/FR-696/S1` first in `test/claude_plugin_test.exs`, then add `references/operator.md`; verify S1; oracle: a card missing `resume --scr` fails S1.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/operator.md -- the card without `resume --scr`
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_test.exs:239 -- "the operator card follows the tool list" (coding-loop/FR-696/S1)
- [x] 2.3 Add the message classes and the new-work path of `coding-loop/FR-698` to `SKILL.md` and `references/playbooks.md`, with the intake branch for a product's platform need.
  {no-behavior: skill text; the cycle splits each operator message and references/playbooks.md holds "An operator's message" with the new-work path and the intake branch; the live check is FR-698 in task 6.x}
- [x] 2.4 Add the never-idle cycle of `coding-loop/FR-700` and the records of `coding-loop/FR-701` (lesson rows, drafts, memory for preferences only) to the cycle and the proactive pass.
  {no-behavior: skill text; cycle item 1 starts every runnable item before it waits, and the proactive pass and references/playbooks.md "Records" write lessons, drafts and decisions, memory for preferences only; the live checks are FR-700 and FR-701 in task 6.x}

## 3. Delegation

- [x] 3.1 Write `coding-loop/FR-702/S1` and `S2` first, then add `ledger repeats` with `delegate_after:` in `Lagrange.Loop.Config` and the MCP form; verify S1 and S2; oracle: grouping by command alone fails S2, since person relays and orchestrator decisions then share a shape.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex -- repeats/3 without its orchestrator-actor filter
  Caught-by: packages/lagrange_loop/test/lagrange/loop/ledger_repeats_test.exs:68 -- "a person's relayed decisions form no shape" (coding-loop/FR-702/S2)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex -- the shape without the reason's class
  Caught-by: packages/lagrange_loop/test/lagrange/loop/ledger_repeats_test.exs:41 -- "three flake reruns form one shape with its keys" (coding-loop/FR-702/S1)
- [x] 3.2 Add the delegation step to the proactive pass, matching an open delegation draft before writing one.
  {no-behavior: skill text; item 2 of the proactive pass reads `ledger repeats --json` and item 3 matches open drafts first; the live check is FR-702 in task 6.x}

## 4. Addresses

- [x] 4.1 After `connect-the-orchestrator-to-its-loop-hosts` task 1.1, write `coding-loop/FR-703/S1` and `S2` first, then resolve `handback: [host:]` and `loop: [staging: [host:]]` through the hosts file and add the check to `mix openspec.check`; replace `./.gatehouse.exs:229`'s address with a host name; verify S1 and S2.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/remote.ex -- the hand-back's seat host used as written, not resolved through the hosts file
  Caught-by: packages/lagrange_loop/test/lagrange/loop/hosts_test.exs:114 -- "a name resolves through the hosts file" (coding-loop/FR-703/S2)
  Fault-injection: packages/gatehouse/lib/gatehouse/hosts.ex -- address?/1 without the `@` form
  Caught-by: packages/gatehouse_openspec/test/host_address_check_test.exs:19 -- "an address in the settings is refused" (coding-loop/FR-703/S1)
  `loop: [staging: [host:]]` stays a name of the host inventory, which `mix host.deploy --host NAME` resolves; the check still refuses an address there. `.gatehouse.exs:229` names `dev1`, recorded with `mix lagrange.loop hosts add dev1 dev1@130.17.17.61 --dir /home/dev1/loops/lagrange --default`.

## 5. The first message

- [x] 5.1 Write `coding-loop/FR-704/S2` first, then make `session-start.sh` start the background `--opening` run for orchestrator sessions only; verify S2; oracle: a hook that checks only the agent and not `LAGRANGE_ROLE` fails a Codex session in task 6.2.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh -- the opening run starts for every session
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/opening_hook_test.exs:83 -- "a lane session prepares nothing" (coding-loop/FR-704/S2)
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh -- the role read from the agent only, not LAGRANGE_ROLE
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/opening_hook_test.exs:81 -- "a lane session prepares nothing" (coding-loop/FR-704/S2)
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh -- the opening run under the gates' MIX_ENV=test store
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/opening_hook_test.exs:83 -- "a lane session prepares nothing" (coding-loop/FR-704/S2)
- [x] 5.2 Add the plugin's `agents/lagrange-orchestrator.md`, which loads the skill and nothing else; check that the plugin manifest loads it in Claude Code, and record how Codex and Cursor start the skill instead.
  {no-behavior: agent definition and manifest entry; `claude plugin validate` passes; Codex and Cursor start through `LAGRANGE_ROLE=orchestrator` and the skill by name, recorded in references/tools.md}

## 6. Live tier and measurement

- [x] 6.1 Write `coding-loop/FR-694/S1` to `S3`, `FR-695/S1`, `FR-697/S1`, `FR-698/S1`, `S2`, `FR-699/S2`, `FR-700/S1`, `FR-701/S1` and `FR-704/S1` as live-tier tests in `ops/test/orchestrator_skill_live_test.exs` over a fixture host; verify each.
  Verify: the live tier (`claude -p --model sonnet`, the stub host, three runs side by side, at least two of three to pass, the bar the operator set on 2026-11-22), run of 2026-11-22: FR-694/S1 to S3, FR-695/S1, FR-697/S1, FR-698/S1, S2, FR-699/S2, FR-700/S1, FR-701/S1 and FR-704/S1 each pass; FR-694/S1 and FR-695/S1 on a rerun after the introduction and the local-only text were tuned.
  {no-behavior: live-tier tests of skill text; the scenarios are the checks}
- [x] 6.2 Run a first and a returning session in Claude Code, Cursor and Codex on a scratch product; record which reached each opening shape.
  Verify: Claude Code (`claude -p --model sonnet`, the plugin's orchestrator agent, the stub host), 2026-11-22: the first session reached the introduction and the returning session the returning shape, at least two of three runs each (FR-694/S1 and S2 in the live tier; a miss writes the opening into thinking only).
  Codex (the ChatGPT app's `codex exec` 0.167, the account's `gpt-6-luna`, the skill under `.agents/skills/`, the stub host as `lagrange-loop` with its tools approved), 2026-11-22: the first session reached the introduction in 49 s (who it is, the host, what the operator decides, the commands, the one waiting question, then Add, Finish, Decide); the returning session reached the returning shape in 64 s (since `accept add-webhooks`, the landing of `add-refunds-api`, what waits in its first 5 lines, then Add, Finish, Decide). Both waited with `inbox --wait 600` and ended with `handoff --check`.
  Cursor: not run, by the operator's decision of 2026-11-22 (design.md, "Decisions made while running the sessions").
  {no-behavior: a recorded run across harnesses; no code}
- [x] 6.3 Measure the time from the first message to the opening with the prepared file and one reachable host; record it as `MEASURED` against the 30 s target.
  Verify: MEASURED 2026-11-22, `claude -p --model sonnet`, the plugin's orchestrator agent, the stub host as the one reachable host, a current `_build/lagrange_opening.json` in the product, three sessions side by side, twice: first message to the first reply text over 400 characters 12.8, 15.5, 15.7, 15.7, 16.3 and 18.4 s, median 15.7 s, all 6 within the 30 s target. Every session still called `brief --orchestrator --opening --json`, which the stub answers at once, so the figure is the model's time; the file saves the real `--opening` run (120 s budget) only on a host. Without the prepared file, over 46 sessions: median 23.3 s, p90 45.3 s, 31 of 46 within 30 s.
  {no-behavior: a measurement; no code}
- [x] 6.4 Run `mix precommit`, `mix openspec.check` and `openspec validate keep-the-orchestrator-working-beside-its-operator --strict`.
  Verify: 2026-11-22, `mix precommit` green on base main at 27b006fa4, `mix openspec.check` exit 0, `openspec validate keep-the-orchestrator-working-beside-its-operator --strict` valid.
  {no-behavior: gate runs; no logic}
