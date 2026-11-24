## Context

The gatehouse-openspec plugin ships the product's OpenSpec skills under
`usage-rules/skills/` and `lagrange-orchestrator` under
`priv/claude_plugin/skills/` (`coding-loop/FR-120`). The loop's roles
are planner, coder and reviewer (the roles table of
`drive-a-loop-from-a-chat-within-limits`); the first two run the
product's skills (`coding-loop/FR-002`, `FR-017`). The reviewer and
the rules every session follows have no skill. Until the runner ships,
the orchestrator emulates the loop in lane mode (`coding-loop/FR-127`).
`run-the-loop-the-same-on-every-host` makes the runner's prompts thin
and names these skills; this change writes them and makes lane mode
leave the runner's records.

## Decisions

### D1. Three Lagrange skills, one job each

| Skill | Who loads it | Job |
|---|---|---|
| `lagrange-orchestrator` (exists) | the operator's chat | decide process, ask product, run lanes or the loop |
| `lagrange-reviewer` | the loop's reviewer; the orchestrator or a review sub-agent in lane mode | judge a hand-back or a finished change, and route it |
| `lagrange-lane-protocol` | every lane and loop session that edits files | how to work in a worktree and hand back |

Each `SKILL.md` stays under 200 lines; detail lives under
`references/`. A skill names no path of one repository (the plugin
test's list) and holds no Cyrillic. Alternative: one large loop skill
(rejected: the reviewer must not load the coder's instructions, and
the orchestrator must not load a lane's).

### D2. The reviewer: deterministic steps, then judgement, then a route

The reviewer runs the checks a command can decide before reading a
line of the diff, so no judgement is paid for a hand-back a command
rejects (the same order as `coding-loop/FR-020`): committed work, the
trial merge and whole-tree gates through `mix gatehouse.handback`, the
verdict record keyed by tree hash (`testing/FR-1034`), protected paths
(approved specs, any `contract.yaml`, the principles, `.githooks/`,
`.gatehouse.exs`), ticked tasks with their verify step and
`Fault-injection:` and `Caught-by:` lines, and the named-app check
(`verification/FR-1008`'s refusal, read from the proposal). Then the
judgement against the specs, skipping style. Then one route:

| Finding | Route |
|---|---|
| a red check, a protected path, a missing tick record, a missing app name | send back to the same lane (lane mode) or a repair run (loop) |
| a blocking finding against the spec | send back or repair |
| an item on the escalation list (`coding-loop/FR-054`) | the person, as one question with options and a recommendation |
| nothing blocking | land |

In the loop the runner has run the commands, so the reviewer, with
Read, Grep and Glob only, reads their results from its prompt and
writes the verdict's JSON; in lane mode the reviewer runs them. One
text serves both, with the split stated in the skill.

### D3. One task commit shape: `mix gatehouse.openspec.task_commit`

A lane commits its own tasks; the loop's runner commits for the coder.
Both call `Gatehouse.OpenSpec.TaskCommit`, whose mix task commits what
is staged with:

- the subject of `coding-loop/FR-237`, TEXT alone, since a kebab-case
  change id and a task number before it fail the commit-msg hook's case
  and 72-character checks (SCR-001);
- trailers `Change: CHANGE` and `Task: TASK`, then the ones the caller
  passes from the closed list `Test-Rewrite:`, `Ratchet-Raise:` and
  `Co-Authored-By:` (the runner passes the session's model as
  `Co-Authored-By:` too, so both carry it).

It refuses when nothing is staged, when the task is not in the
change's `tasks.md`, when the staged `tasks.md` does not tick it, and
on a trailer outside the list. The commit runs through git, so the
hooks run. Alternative: a message format the lane protocol describes
(rejected: a format an agent types by hand drifts, and the parity
check of `coding-loop/FR-142` would fail on a space).

### D4. A lane-mode landing is the runner's landing done by hand

Lane mode follows `coding-loop/FR-020` and `FR-032` step by step, with
the commands the runner calls, as `lagrange-reviewer`'s
`references/landing.md` lists them: the archive commit on the lane's
branch (`openspec archive` and `mix gatehouse.openspec.lock --write`
with `GATEHOUSE_ACTOR=runner`); a rebase on the base head; `mix
gatehouse.handback`, which runs the finish gate and writes the verdict
record; `git merge --no-ff` with a subject naming the change; the
compare-and-swap; the review note under `refs/notes/loop-review` with
the fields `coding-loop/FR-043` lists and `driver: lane`. The only
field that tells the two apart is `driver`, a host field the parity
check normalises. A test runs the recipe's commands, read from the
reference's fenced blocks, so the reference cannot drift from what
works. Once `Mix.Tasks.Lagrange.Loop` loads in the product, the
orchestrator runs approved changes through the local loop instead
(`run-the-loop-the-same-on-every-host`), and lane mode stays for work
that is not an approved change.

### D5. Names checked, effects evaluated

The name check of `coding-loop/FR-121` widens to every `lagrange-*`
skill and adds two kinds of name: a skill (`lagrange-*`, `openspec-*`,
present in the plugin) and a reference file (`references/NAME.md`,
present beside the skill). Each skill ships `evals/evals.json` in the
skill-creator shape (`prompt`, `expected_output`, `files`,
`expectations`), at least three prompts each. The live tier runs each
prompt three times with the skill and grades every expectation with a
grader session; an expectation must hold in two runs of three. The
static tier checks only the file's shape, so the plugin test stays
offline. Alternative: behaviour scenarios only (rejected: they pin a
session's tool calls, not whether the skill triggers and teaches; an
eval set is what a skill edit is measured by).

## Risks / Trade-offs

- [Evals cost tokens] three runs per prompt on the live tier only, run
  when a skill's files change (the tier's affected-file rule).
- [A grader that agrees with anything] each skill's eval set holds one
  prompt whose expectations a copy of the skill without its key section
  fails (`verification/FR-1061/S3`).
- [The reviewer loads the protocol's commit rules] it does not: the
  reviewer skill names only the hand-back format it reads.

## Migration Plan

Skills first (shipped with this proposal at the owner's request, as
`ship-the-orchestrator-skill` did), then the task commit, then the
name check and evals, then the orchestrator's lane playbook edits,
then the lane-mode landing test, then SCR-001's decision.

## Open Questions

None.

## Amendment 2026-11-18 (rules and gates review)

Grounding, checked on this tree:

- `packages/lagrange_loop/lib/lagrange/loop/preflight.ex:72-82`:
  `protocol/1` calls `Skills.find(root, "lagrange-lane-protocol")` and
  passes on `{:ok, _}`, whatever the copy says.
- `Lagrange.Loop.Skills` already resolves a skill to its directory
  (`resolve/3`) and hashes it (`hash/1`, used by the run record of
  `coding-loop/FR-144`), so the run shows which text ran but nothing
  compares it with the shipped text.
- `packages/gatehouse_openspec/.claude-plugin/plugin.json` says version
  `0.2.0` while `packages/gatehouse_openspec/mix.exs` says `0.1.0`, so a
  version string does not identify the skill text.
- Rules review F8: a product's tracked `lagrange-lane-protocol` says
  "Never push" and commit per task, against the shipped skill, and the
  product's read-only list protects `.claude/skills/lagrange-` so no agent
  can refresh it.

### D6. Compare hashes with the resolved package, refuse any difference

Preflight resolves each `lagrange-*` skill the roles invoke (the lane
protocol for every session, `skills: [review:]` when it is a `lagrange-*`
name) and compares `Skills.hash/1` of the found directory with
`Skills.hash/1` of `Application.app_dir(:gatehouse_openspec,
"priv/claude_plugin/skills/<name>")`. Equal passes; anything else stops
the start. The hash decides for a plugin source too, since the plugin
version and the package version disagree today. An installed copy from
`mix gatehouse.openspec.skills` is byte-equal and passes; a vendored,
edited copy fails. Alternative: compare the plugin version. Rejected: two
version strings exist and neither changes with a skill edit.

Enforcement: `Lagrange.Loop.Preflight`, which `mix lagrange.loop` runs
before any turn; the check replaces `protocol/1`.

### D7. Product lines live in an extension skill

A product that needs more lane rules writes its own skill and names it
under `loop: [skills: [extends: %{"lagrange-lane-protocol" => name}]]`.
`Lagrange.Loop.Prompt` names the extension right after the Lagrange
skill, and the shipped skill's opening says to load the extension the
prompt names. Preflight resolves the extension and refuses a
`lagrange-` name, so a product cannot ship a second copy under a
Lagrange name. Alternative: let the product patch the shipped skill
through overrides. Rejected: two texts for one skill is the drift F8
found.

Enforcement: `Lagrange.Loop.Preflight` (resolution and name) and
`Lagrange.Loop.Prompt` (order), both under `lagrange_loop`'s tests.

### D8. The rule block is generated from the registry

The skills' rule lines move into one block per skill between
`<!-- rules: generated -->` and `<!-- rules: end -->`. The block is the
output of the rules registry's generator (owned by
`declare-every-rule-in-one-registry`) for the skill's actor and role. The
plugin test regenerates each block and compares; it also fails a
generated line repeated outside the block, so a rule has one text. The
markers of `coding-loop/FR-147` (`git -C`, `--no-verify`, `git stash`)
then come from registry entries, and the FR-147 test keeps passing.
Prose that is not a rule (how to write a hand-back, examples) stays
hand-written outside the block.

Enforcement: `test/claude_plugin_test.exs` in `gatehouse_openspec`, run
by `mix precommit`.

### Reuse record (amendment)

Checked: `Lagrange.Loop.Skills` (`resolve/3`, `hash/1`, reused as they
are), `Gatehouse.OpenSpec.SkillsInstall` (records the SHA-256 of what it
installs; the installed copy matches by construction, so preflight needs
no second record), `Lagrange.Loop.Config` (`skills:` section, which gains
`extends:`), `Lagrange.Loop.Prompt`, `gatehouse.doc_rules` (the generator
the registry change extends; this change calls it, it does not add one).

### Forward review (amendment)

- Deletes: `Preflight.protocol/1`'s name-only test and the hand-written
  rule lines of the three shipped skills.
- A product with an edited tracked copy stops at its next loop start;
  the line names the fix, and the product's own change deletes the copy.
- Tasks 7.3 runs only after the registry's generator lands; 7.1 and 7.2
  do not wait for it.
