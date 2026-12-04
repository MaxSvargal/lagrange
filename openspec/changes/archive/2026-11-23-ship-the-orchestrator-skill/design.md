## Context

The loop drafts specify the orchestrator's powers and limits from the
loop's side: which commands take `--by orchestrator`
(`coding-loop/FR-009`), which items reach it and which the runner keeps
for the person (`coding-loop/FR-054`), what `approve --by orchestrator`
refuses (`verification/FR-1008`). They do not say how a chat session
learns its job. This change ships that as a skill and checks it against
the drafts, so the skill cannot name a tool the loop does not have or
miss an escalation entry the runner routes to the person.

The skill's files ship with this change's proposal, ahead of approval,
at the owner's request; the tasks verify and harden them.

## Decisions

### Names, where the drafts leave a choice

| Question | Drafts say | Chosen |
|---|---|---|
| MCP server name in the chat's settings | not named; `mix lagrange.loop mcp` over SSH (`drive-a-loop-from-a-chat-within-limits` design) | `lagrange-loop`, so tools read `mcp__lagrange-loop__<command>` |
| MCP tool names | "every `mix lagrange.loop` subcommand except `mcp` and `setup`" (`coding-loop/FR-009`) | the subcommand name, exactly: `status`, `inbox`, `answer`, ... |
| `watch status` (`start-a-loop-when-a-change-is-approved` proposal) | one place calls a tool `watch status` | no such tool; `watch` is the subcommand and the skill uses `status` to read state |
| "the digest's MCP tool" (`read-a-loops-sessions-and-report`) | unnamed | `transcript` |
| `deploy` tool | "the loop's MCP tool `deploy`" runs `deploy --staging` (`coding-loop/FR-045`) | `deploy --staging` |
| Tool arguments | "each doing what the command line does" | the skill writes calls in command-line form; the check compares names only, never argument schemas |
| `--by orchestrator` on `tune`, `plan`, `comment`, `stop`, `gc` | not in FR-009's list; `coding-loop/FR-068/S1` says the run event names the MCP server | the skill passes `--by orchestrator` only on FR-009's nine deciding commands; the MCP server marks the rest (`coding-loop/FR-014`) |

### Where the skill lives and how it installs

`priv/claude_plugin/skills/lagrange-orchestrator/`, listed as a second
entry of the manifest's `skills`. The plugin's existing skills live in
`usage-rules/skills/`, which `usage_rules` also syncs into products'
own skill folders; the orchestrator skill is a plugin feature for the
person's chat, not a rule a product's coder reads, so it stays out of
that sync. Claude Code reads `skills` as a string or a list of
directories, so the existing install path (the repository's
`.claude-plugin/marketplace.json`, then installing `gatehouse-openspec`)
picks it up with no new step.

### Two modes

Loop mode is the target. Lane mode exists because the loop server is
not built and the owner runs lanes today; the roles table rejected "the
chat spawns and watches coder sessions" for the loop but keeps it "fine
for one-off parallel work outside the loop". The skill picks the mode
from the connected MCP tools and never mixes them for one change. Lane
mode applies the loop's numbers itself (`session_tokens` 220000,
`soft_share` 0.8, `batch_tasks` 6, models per blast radius from
`loop: [models:]`, weekly pacing by plan) so behaviour does not change
when the loop takes over.

### Process, product, escalation

Three classes, decided by two tests in order: does the runner route it
to the person (escalation), would a user of the built product notice
the answer (product); otherwise process. Process is decided at once with
a recorded reason. Product and escalation are batched into one message
per turn in a fixed format (options, consequences, `Recommended:`,
what it blocks). The orchestrator keeps working on everything the
answer does not block, and records each answer in the repository.

### The escalation list is assembled, not invented

`references/questions.md` lists: the FR-054 entries; FR-1008's three
refusals; from principle X a push, a production deploy and spending past
the budget; and from the pacing and approval drafts, bounds, the plan,
`weekly_tokens:`, `resume --rule`, `seen` and `scr revert`. The last two
are this change's reading: `seen` hides rule approvals from the person
who has not seen them (`coding-loop/FR-029`), and `scr revert` undoes a
spec decision and counts toward the breaker (`coding-loop/FR-036`). The
name check (`coding-loop/FR-124/S2`) fails when a FR-054 entry or a
FR-1008 refusal is missing.

### Orchestrator-written drafts are the person's to approve

A draft the orchestrator writes for a risk or an improvement goes to the
operator in the next batch. The orchestrator never approves it: the
person owns the specification (principle X), an author approving its own
proposal skips that owner, and `coding-loop/FR-041` already forbids the
loop approving its own follow-up drafts. The open drafts are the debt register; the skill keeps
no list of its own.

### Metadata

`autonomy:` is left out although `pace-the-loop-to-a-weekly-budget-and-tune-it-live`
carries it: `verification/FR-1010` makes the status check report it.

## Conflicts with the drafts

1. **"Review hand-backs, then merge or send back."** In loop mode the
   runner lands a change after its reviewer passes (`coding-loop/FR-020`,
   `coding-loop/FR-032`), and `accept`/`reject` of a landed change refuse
   `--by orchestrator` (`coding-loop/FR-043`). The orchestrator therefore
   merges and sends back only in lane mode. In loop mode its "send back"
   is `plan CHANGE --note` for a running change, `comment` (a follow-up
   draft) for a landed one, and `escalate`. The drafts are not edited.
2. **"Ask the operator product questions."** The drafts route only the
   escalation list to the person and let the orchestrator answer every
   other item. A product question the spec does not answer is not on the
   FR-054 list, so the runner sends it to the orchestrator; the skill
   then `escalate`s it with a reason. This widens the person's share as
   FR-054 allows and edits no draft.
3. **Weekly pacing.** The owner says weekly limits only; the pacing draft
   also computes "today's share" for the forecast
   (`coding-loop/FR-062`). The skill paces by the weekly ceiling and
   never by a daily figure; the draft's daily share stays a forecast
   input. No conflict in behaviour, noted for the reader.

## Decisions made while building the name check

- A requirement "names the loop's MCP server" when its text says "MCP
  server", names `mix lagrange.loop mcp`, or cites `coding-loop/FR-009`
  (the requirement that defines the server's tools). Without the last
  form `inbox`, which `coding-loop/FR-037` names while citing FR-009/S2,
  would count as unnamed.
- Only requirement text counts, not scenarios, so a scenario's example
  name (`approve_all` in FR-121/S1) cannot vouch for itself.
- `references/tools.md` writes tools in command line form; the check
  reads the first word of each code span in its `##` sections other than
  the mix commands section as a loop tool name.
- The built server's tool list is read from `tools/0` on
  `Mix.Tasks.Lagrange.Loop`. A module that loads without it fails the
  check, so the day the module lands the check asks for the wiring
  instead of silently reading the drafts.
- FR-054 entries and FR-1008 refusals are matched by text: each clause
  of the requirement's list (split at commas, "or" and "and", with "a
  change request" carried into that entry's clauses) must have all its
  content words in one bullet of the escalation section; FR-1008's must
  be in the bullet list that follows the paragraph citing it. The
  reference was reworded to quote the requirements' clauses.

## Decisions made while running the live tier

- 2026-11-22, the operator: "Accept. Sonnet must pass. Tune it if
  needed." A live scenario passes when at most one run in three fails;
  every run is `claude -p --model sonnet`. A run varies with the model,
  so three of three in one run was not repeatable.
- 2026-11-22, the operator: "Keep chatting in the operator's language
  and test it in English only. All artifacts and files only in English.
  Chat in language of request." FR-123/S2 sends English messages and
  checks that the question is English and that the draft holds no
  letter outside the Latin script; no file of the repository, the tests
  included, holds another language.
- An oracle removes a rule from every place the plugin states it (both
  skills and their references), and a fixture carries no hint the rule
  would give: the stale refusal names only the revs, the park item only
  its findings, and the red lane's id collides only in the trial merge
  with a base that moved after the lane branched.

## Alternatives rejected

- **The skill in `usage-rules/skills/`.** No manifest change, but
  `usage_rules` sync would copy the orchestrator's instructions into
  every product's coder skills, where a coder must never act as the
  orchestrator.
- **An MCP server entry in the plugin manifest.** The server runs on the
  loop's machine over SSH with a product path; a plugin cannot know it.
  The tool reference shows the one `claude mcp add` line instead.
- **A behaviour check by reading the skill's text.** Text tests prove a
  sentence exists, not that a session follows it. The behaviour
  scenarios run a session against a stub server in the live tier.

## Reuse record

- `priv/claude_plugin/` and `.claude-plugin/plugin.json`: the plugin and
  its manifest, extended by one list entry.
- `test/claude_plugin_test.exs`: its repository-path check now covers the
  new skill; FR-120's scenarios join it.
- `Mix.Task.get/1`, `Mix.Project.config/0` aliases and
  `Gatehouse.OpenSpec` tree reading for the name check: no new parser.
- `Lagrange.Engine.Mcp` (from `drive-a-loop-from-a-chat-within-limits`)
  for the stub loop server once built; until then a stub script speaks
  the MCP `tools/list` and `tools/call` messages and records calls.
- The `:integration_cli` tier and `LAGRANGE_INTEGRATION_CLI` switch for
  the live scenarios (`testing/FR-052`).
- `mix gatehouse.brief` (built) and `mix gatehouse.handback`
  (`hand-back-a-lane-after-a-trial-merge`) for lane mode.

## Enforcement

- FR-120: `test/claude_plugin_test.exs` in `mix precommit`'s package
  suite.
- FR-121 and FR-124/S2: `ops/test/orchestrator_skill_names_test.exs` in
  `mix prepush`.
- FR-122 to FR-127 behaviour: `ops/test/orchestrator_skill_live_test.exs`
  in `mix test.live` (`:integration_cli`). Unenforced between live runs.
- The escalation boundary itself is enforced by the runner's refusals
  (`coding-loop/FR-054`) and the approve command (`verification/FR-1008`);
  a push is unenforced (principle X's stated gap).

## Assumptions

- Claude Code accepts a list for the manifest's `skills`. MEASURED
  2026-11-05 with Claude Code 2.1.280: `claude plugin validate --strict`
  passes the plugin and the marketplace; with `CLAUDE_CONFIG_DIR` set to
  a scratch directory, `claude plugin marketplace add <repo>`, `claude
  plugin install gatehouse-openspec@gatehouse` and `claude plugin
  details` list seven skills, `lagrange-orchestrator` among them; a copy
  whose `skills` is the single string `./usage-rules/skills/` lists six,
  without it. A `claude -p --plugin-dir` session registers
  `gatehouse-openspec:lagrange-orchestrator` in its init event, but a
  child session here could not sign in, so whether the trigger phrase
  loads the skill is left to the live tier (task 3.2).
- The loop server's tool list is readable without a running loop
  (a function on the server module, or `tools/list` over a short-lived
  stdio session).
- `.gatehouse.exs` holds the `loop:` settings the skill reads.

## Risks / Trade-offs

- **Behaviour tests are non-deterministic.** A live scenario can pass or
  fail on model variance. Each runs three times and passes on all three;
  a flake is a defect in the scenario's setup, never retried away.
- **The skill can drift from a draft that changes after approval.** The
  name check catches names; it does not catch a changed meaning. The
  proactive pass's rule (read the drafts ahead of the loop) mitigates.
- **Lane mode duplicates runner logic in prose.** It is a bridge; once
  the loop server ships, a draft should remove lane mode's merge step or
  confine it to work outside the loop.

## Open Questions

- Should lane mode stay after the loop server ships, for one-off work
  outside the loop, or be removed?
- Should the person's language for chat be stored (a setting) or read
  from each message, as now?
