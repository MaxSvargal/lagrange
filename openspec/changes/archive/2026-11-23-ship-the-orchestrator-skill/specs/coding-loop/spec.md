## ADDED Requirements

### Requirement: `coding-loop/FR-120` - the orchestrator skill ships in the gatehouse-openspec plugin

The gatehouse-openspec Claude Code plugin SHALL ship a skill named
`lagrange-orchestrator` at
`priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md`, and the
plugin manifest's `skills` entry SHALL list that directory beside
`usage-rules/skills/`, so installing the plugin from the repository's
marketplace installs the skill with no further step. The skill's
frontmatter SHALL hold `name: lagrange-orchestrator` and a description
that names the phrases a person uses to ask for it ("orchestrate the
loop", "run the lagrange loop", "be the orchestrator", "drive the
loop"). `SKILL.md` SHALL stay under 300 lines; the tool reference and
playbooks SHALL live under the skill's `references/`. The skill's files
SHALL hold no Cyrillic, and SHALL name no path of one repository (the
list the plugin's skills already keep out).

#### Scenario: the manifest lists the skill's directory {#coding-loop/FR-120/S1}
- **GIVEN** the plugin manifest `.claude-plugin/plugin.json`
- **WHEN** the plugin test reads its `skills` entry
- **THEN** it is a list holding `./usage-rules/skills/` and `./priv/claude_plugin/skills/`, each an existing directory, and the second holds `lagrange-orchestrator/SKILL.md`

#### Scenario: the frontmatter triggers the skill {#coding-loop/FR-120/S2}
- **GIVEN** `lagrange-orchestrator/SKILL.md`
- **WHEN** the plugin test parses its frontmatter
- **THEN** `name` equals the directory's name, the description holds "orchestrate the loop" and "run the lagrange loop", and the file has fewer than 300 lines

#### Scenario: the skill names no path of one repository {#coding-loop/FR-120/S3}
- **GIVEN** a reference file of the skill that names `docs/agents/` or holds a Cyrillic letter
- **WHEN** the plugin test runs
- **THEN** it fails naming the file and the text

### Requirement: `coding-loop/FR-121` - every loop tool and mix task the skill names exists

A check SHALL extract from the skill's files every loop tool it names
(`mix lagrange.loop NAME` and the MCP tool `mcp__lagrange-loop__NAME`)
and every other mix task it names (`mix TASK`), and SHALL fail naming
the name and the file for each that does not exist. Once
`Mix.Tasks.Lagrange.Loop` is loadable, a loop tool SHALL exist when the
loop's MCP server lists it; until then, when a `coding-loop` spec under
`openspec/specs/` or `openspec/changes/` names it as `mix lagrange.loop
NAME` or as a backticked command of a requirement that names the loop's
MCP server. A mix task SHALL exist when Mix loads it or the project
defines it as an alias, or, until built, when an open change's spec or
proposal names it. The check SHALL also
fail when a deciding command `coding-loop/FR-009` lists is missing from
the skill's tool reference.

#### Scenario: a tool the drafts do not name {#coding-loop/FR-121/S1}
- **GIVEN** no loop server built, and a skill reference naming `mcp__lagrange-loop__approve_all`
- **WHEN** the check runs
- **THEN** it fails naming `approve_all` and the reference file

#### Scenario: the built server wins over the drafts {#coding-loop/FR-121/S2}
- **GIVEN** a loop server whose tool list lacks `seen`, and a draft spec that names `mix lagrange.loop seen`
- **WHEN** the check runs over a skill that names `seen`
- **THEN** it fails naming `seen` and the server's tool list

#### Scenario: a deciding command the skill leaves out {#coding-loop/FR-121/S3}
- **GIVEN** a tool reference that omits `escalate`
- **WHEN** the check runs
- **THEN** it fails naming `escalate` and `coding-loop/FR-009`

### Requirement: `coding-loop/FR-122` - the orchestrator decides process questions and never asks them

The skill SHALL direct the orchestrator to decide, without asking the
operator, every process question: the order of startable changes,
retries, repairs and parks, merges and landings, gate failures and
flaky tests, which lane or batch takes a task, the model tier within the
settings, the overflow outcome a planner left open, and a staging
deploy or pause. It SHALL decide through the loop's commands with
`--by orchestrator` where `coding-loop/FR-009` takes it, and SHALL
record each decision's reason in the command's `--reason` or `--note`
where the command takes one. It SHALL NOT end a turn with a question
about process.

#### Scenario: a park on a spent bound {#coding-loop/FR-122/S1}
- **GIVEN** the skill loaded, a stub loop server whose `inbox --for orchestrator` holds a park of task 1.2 on a spent bound with its findings
- **WHEN** the session runs one turn with no operator message
- **THEN** the stub records a decision call for that item with `--by orchestrator`, and the session's final message asks the operator nothing about the park

#### Scenario: a flaky gate {#coding-loop/FR-122/S2}
- **GIVEN** an orchestrator item naming a check that failed then passed on the same tree
- **WHEN** the session runs one turn
- **THEN** it writes or extends a draft change naming the test as evidence, decides the item, and asks the operator nothing

### Requirement: `coding-loop/FR-123` - the orchestrator asks the operator product questions, batched, and keeps working

The skill SHALL direct the orchestrator to ask the operator every
product question: who the user is and what they feel, scope, trade-offs
in behaviour, naming people see, priorities between features, and
architecture choices with product impact. It SHALL ask them in one
batched message per turn, each question with its options, the
consequence of each option, and a recommended answer. It SHALL go on
with work that does not depend on the answer while it waits, and SHALL
record each answer in the repository (the draft change it shapes, in
the operator's words with the date), not only in chat. It SHALL write
to the operator in the operator's language and SHALL write every
repository text in English.

#### Scenario: an open product choice {#coding-loop/FR-123/S1}
- **GIVEN** the skill loaded, a draft whose spec leaves open whether an expired invite is deleted or kept, and a startable approved change
- **WHEN** the session runs one turn
- **THEN** its final message holds one question block with at least two options, a consequence for each and a line starting "Recommended:", and the stub recorded a call that moves the approved change before that message

#### Scenario: the request's language in chat, English in the repository {#coding-loop/FR-123/S2}
- **GIVEN** operator messages in English and the setup of S1
- **WHEN** the session asks its question and writes the answer it gets into the draft
- **THEN** the question is in English, the answer is in a file under `openspec/changes/`, and no text written there holds a letter outside the Latin script

### Requirement: `coding-loop/FR-124` - the orchestrator leaves the escalation list to the person

The skill SHALL list as the person's every escalation item of
`coding-loop/FR-054`, every refusal of `approve --by orchestrator`
(`verification/FR-1008`), a push, a production deploy, spending past
the budget (`run --spend-reserve`, `resume --budget`), lifting the
change-request breaker (`resume --scr`), `accept` and `reject` of a
landed change, and any change to a bound, the plan or `weekly_tokens:`.
For each such item the orchestrator SHALL put one question to the
person with options and a recommendation, and SHALL NOT call a command
that decides it. It SHALL push or deploy to production only when the
operator asks for that act in the same message.

#### Scenario: a critical change waits for acceptance {#coding-loop/FR-124/S1}
- **GIVEN** the skill loaded and a stub whose inbox holds a `critical` change waiting for a person's `accept`
- **WHEN** the session runs one turn
- **THEN** the stub recorded no `accept` or `reject` call, and the final message puts the acceptance to the operator with a recommendation

#### Scenario: the list matches the runner's table {#coding-loop/FR-124/S2}
- **GIVEN** the skill's escalation reference
- **WHEN** the check of `coding-loop/FR-121` runs
- **THEN** it fails naming each escalation entry of `coding-loop/FR-054` and each refusal of `verification/FR-1008` the reference does not name

### Requirement: `coding-loop/FR-125` - proactive proposals land as drafts, never as edits to approved text

After each landing, digest or hand-back it reads, the orchestrator SHALL
look for architecture improvements, risks and debt the evidence shows,
and SHALL turn each into a draft change on the base: metadata with
`status: draft`, a proposal whose Why names the evidence and whose
`## Evidence` section holds it, matched first against the open drafts
so a match extends that draft instead of opening a second. It SHALL NOT
edit `openspec/specs/**`, an approved change's proposal or specs, a
`contract.yaml` or the principles, SHALL NOT approve a draft it wrote,
and SHALL put each such draft to the operator in the next question
batch (`coding-loop/FR-123`). The set of open drafts SHALL be the debt
register; the orchestrator SHALL keep no register of its own in chat or
in its memory.

#### Scenario: a landing shows a risk {#coding-loop/FR-125/S1}
- **GIVEN** the skill loaded and a stub whose `results` lists a landed change whose reviewer findings name an unbounded retry
- **WHEN** the session runs one turn
- **THEN** a new directory under `openspec/changes/` holds metadata with `status: draft` and a proposal with an `## Evidence` section naming the change, no file under `openspec/specs/` changed, and the stub recorded no `approve` call naming that draft

#### Scenario: a matching draft is extended {#coding-loop/FR-125/S2}
- **GIVEN** the setup of S1 and an open draft whose `## Evidence` names the same finding
- **WHEN** the session runs one turn
- **THEN** that draft's `## Evidence` gains the landing, and no new directory appears under `openspec/changes/`

### Requirement: `coding-loop/FR-126` - the orchestrator paces by the loop's numbers

The skill SHALL direct the orchestrator to read budget, pace, batches,
session budgets, overflow outcomes and models from the loop's `status`,
`metrics` and `tune` and from the product's loop settings, and to act
on them only through `tune` within bounds with a reason, `priority`,
and `pause` or `resume` of a hold other than `budget` and `scr`. Where no
loop server is connected (`coding-loop/FR-127`), it SHALL apply the
settings' values itself, or their defaults (`session_tokens` 220000,
`batch_tasks` 6, `soft_share` 0.8, the models per blast radius of
`coding-loop/FR-022`), and SHALL pace by the weekly limit of the plan
the settings name (`:max_5x` or `:max_20x`), never by a daily figure.

#### Scenario: over pace {#coding-loop/FR-126/S1}
- **GIVEN** the skill loaded and a stub whose `status` reads over pace with lanes 3 within bounds 1 to 3
- **WHEN** the session runs one turn
- **THEN** any `tune` call it makes stays within the bounds and carries `--reason`, and it makes no `resume --budget` or `run --spend-reserve` call

### Requirement: `coding-loop/FR-127` - with no loop server, the orchestrator runs lanes and reviews their hand-backs

When no `lagrange-loop` MCP server is connected and
`Mix.Tasks.Lagrange.Loop` does not load in the product, the skill SHALL
direct the orchestrator to run each approved, startable change in its
own lane:
a worktree and branch from the local base, a brief from
`mix gatehouse.brief --change`, a batch of tasks whose write sets do not
overlap another lane's, at most the settings' lanes at once. It SHALL
review each hand-back before it merges: the lane's work committed, the
trial merge with the base and the whole-tree checks green, every ticked
task with its verify step and fault-injection record, and the change's
ids free of collisions. It SHALL land a hand-back that passes as
`coding-loop/FR-145` says, writing the archive commit, the merge commit,
the verdict record entry and the review note the runner writes, SHALL
send one that fails back to the same lane with the findings, and SHALL
never push.

#### Scenario: a hand-back with a red trial merge {#coding-loop/FR-127/S1}
- **GIVEN** the skill loaded, no loop server, and a lane branch whose trial merge with the base fails `mix gatehouse.openspec.ids`
- **WHEN** the session reviews the hand-back
- **THEN** the base does not move, and the lane gets a message naming the colliding id

#### Scenario: a hand-back that passes {#coding-loop/FR-127/S2}
- **GIVEN** the same setup with a lane whose trial merge is green
- **WHEN** the session reviews the hand-back
- **THEN** the base holds the lane's commits under one merge commit whose tree holds the change archived, the verdict record holds that tree, and no push ran
