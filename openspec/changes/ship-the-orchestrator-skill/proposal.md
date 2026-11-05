## Why

The loop drafts give the orchestrator a role and no instructions. The
roles table of `drive-a-loop-from-a-chat-within-limits` says the agent in
the person's chat approves what needs no person, sets `priority:`,
answers the loop's questions it can, and deploys or pauses staging
(`coding-loop/FR-009`, `coding-loop/FR-054`), and principle X says the
orchestrator puts each escalation case to the person as one question
with options and a recommendation. Nothing tells a chat session any of
this. Each session that orchestrates today is briefed by hand, and the
brief drifts: the owner's corrections ("never ask about process", "keep
launching lanes past deadlines", "risks become specs, no debt left")
live in one person's memory files, not in the repository.

The owner's decisions of 2026-11-05 set what the orchestrator does:

- The person writes proposal and specs; development then runs without a
  person.
- Process questions (order, retries, merges, gate failures, flakes, which
  lane) the orchestrator resolves itself and never asks. Product
  questions (who the user is, what they feel, scope, behaviour
  trade-offs, naming, priorities, architecture with product impact) it
  asks the operator proactively, batched, each with a recommended answer
  and the consequence of each option, and it keeps working while it
  waits.
- After each landing or digest it proposes architecture improvements and
  debt prevention as draft changes, reviews hand-backs, and keeps the
  debt register in the repository.
- It never pushes or deploys production without the person's explicit
  request.

## What Changes

- **A skill, `lagrange-orchestrator`, ships in the gatehouse-openspec
  plugin.** `priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md`
  holds the role, the two modes, the session start, the cycle, the
  decide-or-ask rule, the question format, the proactive pass, approvals,
  pacing and the never-list; `references/` holds the tool reference, the
  question classes with the exact escalation list, playbooks per inbox
  item and lane mode. The manifest's `skills` entry lists the directory,
  so the existing install path (the repository's marketplace and
  `/plugin install gatehouse-openspec`) installs it.
- **Two modes.** Loop mode drives the loop through the `lagrange-loop` MCP
  server (`mix lagrange.loop mcp`). Lane mode, used while no loop server
  is connected, runs approved changes as lanes and reviews each
  hand-back with the trial merge of `hand-back-a-lane-after-a-trial-merge`
  before merging into the local base.
- **A check keeps the skill's names true.** Every loop tool and mix task
  the skill names must exist: in the built loop server's tool list and
  Mix's tasks, or, until built, in the drafts' specs.
- **Behaviour scenarios run the skill.** Live-tier tests run a session
  with the skill against a stub loop server and assert the calls it makes
  and the message it ends with.

## Non-Goals

- Building the loop's MCP server or any `mix lagrange.loop` command. The
  drafts this change depends on build them.
- Changing the runner's routing table or the approve command's refusals.
  The skill mirrors them; the runner enforces them.
- An orchestrator that runs without a chat. Nothing unattended may depend
  on it (`coding-loop/FR-054`).
- A hook that blocks `git push` from the orchestrator. Principle X keeps
  the orchestrator trusted to name itself; a guard is a separate change
  if the trust fails.
- Product-specific instructions. The skill names no path of one
  repository; a product's own rules stay in its project files.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-120` to `coding-loop/FR-127`, the
  orchestrator skill, its name check and the behaviour it directs.

## Impact

- `packages/gatehouse_openspec`: `priv/claude_plugin/skills/lagrange-orchestrator/`,
  `.claude-plugin/plugin.json` (`skills` becomes a list),
  `test/claude_plugin_test.exs`, `CHANGELOG.md`.
- `ops` (app `lagrange_ops`): `test/orchestrator_skill_names_test.exs`
  (the name check) and
  `test/orchestrator_skill_live_test.exs` (live tier, a stub loop server).
- `.claude-plugin/marketplace.json`: the plugin's description.

## Consumers

- A person's chat on any product that installs the plugin and runs the
  loop.
- Lagrange's own orchestrator sessions, which today are briefed by hand.

## Evidence

- The roles table and FR-054 routing in
  `openspec/changes/drive-a-loop-from-a-chat-within-limits/design.md`.
- Principle X as amended by `keep-people-on-the-specs-and-agents-on-the-code`.
- The owner's decisions of 2026-11-05 quoted under Why.
