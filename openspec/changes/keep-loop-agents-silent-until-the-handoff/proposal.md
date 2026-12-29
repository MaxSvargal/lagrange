## Why

The owner observed on 2026-11-07, running coding loops and an
orchestrator, that loop agents write prose nobody reads. They narrate
between tool calls ("Now I will read the spec, then run the tests") and
end with long reports. This is the owner's observation, not a
measurement; `record-agent-work-in-one-event-shape` and
`learn-agent-practices-from-run-metrics` ingest the transcripts that
would measure it, and this draft adds the one count they lack.

The cost is real on three counts:

- **Output tokens are the dearest kind.** The loop's own weights for the
  weekly ledger price an output token at five times an input token and
  fifty times a cache read (`input 1.0, cache_creation 1.25, cache_read
  0.1, output 5.0`, `pace-the-loop-to-a-weekly-budget-and-tune-it-live`).
- **Every turn re-sends the earlier narration as context.** Narration
  written at turn 3 is read again, as input or cache read, at each of
  the following turns of the session, and it counts against
  `session_tokens` (`coding-loop/FR-052`), so it brings the soft limit
  and the session rotation of `coding-loop/FR-053` closer.
- **Time.** Output is generated at a few tens of tokens a second; a
  paragraph before each of forty tool calls is minutes of wall time a
  task.

What people and later agents actually read is short and lives elsewhere:
commit messages, spec and SCR text, the decision log, the questions in
the person queue, and the final handoff that the orchestrator or the
next task consumes. Today that handoff is prose. The coder's closing
note asks for "what was done, what is fragile, what is next"
(`coding-loop/FR-033`), a lane's final message is "a summary of the
report" (`coding-loop/FR-154`), and the next session or the orchestrator
reads it as text. Most of what it says is already known to the platform
(the head sha, the ticked tasks, the gate verdicts, the failure report),
so writing it again is output spent on a fact the tooling could print.

## What Changes

- **Silent loop agents** (`coding-loop/FR-221`). One quiet rule, the
  same bytes, in every loop role's system prompt, the `lane-worker`
  definition and the lane protocol skill: no text between tool calls;
  text only in files, commits, spec text, log rows and the handoff
  record. Thinking and effort are not cut: the effort stays the class
  entry's. The session ingest gains a seventh waste signal,
  `narration`, counted from the transcript and stored as counts, and the
  practice file gets a row that names it.
- **One structured handoff record** (`coding-loop/FR-222`). At the end of
  a task or lane the platform writes one record against a schema: status,
  shas, tasks, gates run with verdicts, failures with classes, open items
  and decisions. The tooling computes every field it can from git, the
  verdict record, the failure report and the run's events; the agent
  writes only the open items and decisions, in short bounded strings. The
  record is stored in the run record, the next session and the
  orchestrator read it, and a human summary is rendered from it only
  where a person reads: the person queue, the landing summary, or a
  report on request.
- **Quiet tool output, balanced** (`testing/FR-1108`). Under
  `GATEHOUSE_ACTOR=agent`, which the loop sets, the gates, the Gatehouse
  tasks, the git hooks and the test runs print one line per step and the
  failures, and write the full log to disk with its path. Identical
  warnings print once with a count and only the top few are shown; a
  failure keeps the assertion diff, the stacktrace trimmed to the app's
  frames, the seed and the file and line. `--verbose` restores the full
  output. The weekly report counts how often agents open the full log
  and the repair rounds per failure, and names the rule "digest too
  terse" when either rises.
- **A stable cache prefix** (`coding-loop/FR-223`). Every prompt and
  every brief puts the stable content first (rules, practices, usage
  rules, the task table) and the variable task last; the stable part is
  rendered once per run, so nothing edits it mid-run, and each session
  records its prefix hash and the cache share of its first call.
- **Early exit on a missing environment** (`coding-loop/FR-224`). A gate
  step may declare `services:` beside `tools:`; an agent's own command
  that meets a missing tool or service gets a one-line hint from a
  plugin hook and the session stops; the loop sends the wait to the
  orchestrator with the fix, spends no coder turn while it waits, and
  resumes the task when the probe passes.
- **Early hand-off in place of compaction** (`coding-loop/FR-226`). A
  loop task is a fresh headless session that stops at a context share
  chosen on cost and quality, writes the handoff record, and hands the
  next session that record, the git log and the task ledger. The CLI's
  automatic compaction stays on as a safety valve, set with a wide margin
  above that threshold, and a compaction that happens is an incident
  event the metric counts. A repair resumes the session only while it is
  small; past a round count or the threshold it starts fresh from the
  record. A long-lived orchestrator hands off at a batch boundary before
  compaction, from its handoff file, and never compacts and then resets.
  Bulky reads go to subagents and stale tool results are cleared, in
  place of summarising. The trigger of
  `hand-the-orchestrator-to-a-fresh-session` that fires after a
  compaction is amended by an SCR there.
- **A subagent policy** (`coding-loop/FR-227`). Each role declares
  whether it may spawn subagents, on which model and how many; a hook
  denies a spawn past the count, a parallel spawn, a nested spawn and
  another model; their tokens count against the task budget; parallel
  work stays with the lanes; the metric records spawns and subagent
  tokens per task.
- **Tokens per task as a metric, with a budget** (`coding-loop/FR-225`).
  A task has a budget in weighted tokens, by class; passing it ends the
  task as an overflow of kind `spend` with a handoff record of status
  `over_budget`. `metrics` shows tokens per task, the output share,
  narration bytes and the first-call cache share per class, and
  `metrics --compare DATE` compares the 14 days before a date with the
  14 days after, for the same classes.

## Already Covered, Not Repeated

- `learn-agent-practices-from-run-metrics` (`coding-loop/FR-204`,
  `FR-205`) counts six waste signals, among them `long_report`, and keeps
  the practice file. This change adds a seventh signal and one row; it
  adds no hook that warns on prose, because a hook cannot see a text
  block before the model has written it.
- `record-agent-work-in-one-event-shape` (`coding-loop/FR-168` to
  `FR-171`) records tokens, price, reliability and review dispositions.
  This change reuses its events and adds no table.
- `run-a-change-through-a-coding-loop` (`coding-loop/FR-033`) already
  holds that a session starts from a handoff built from files and git,
  that no model summarises a session and that the fixed text precedes the
  task. The record of this change is the closing note made a schema; the
  prefix rule is `coding-loop/FR-033`'s, made exact and measured.
  `coding-loop/FR-052` and `FR-053` already rotate a session on a soft
  context limit and cover an overflow; `coding-loop/FR-225` adds a spend
  budget and `coding-loop/FR-226` lowers the stop and counts compaction, and counts subagent tokens in the spend.
- `start-and-hand-back-a-lane-by-command` (`coding-loop/FR-153`,
  `FR-154`) already makes a lane's report a file its state writes. The
  record of `coding-loop/FR-222` is that report widened with the fields
  below; no second file.
- `run-the-loop-the-same-on-every-host` (`coding-loop/FR-143`) fixes the
  prompt's fields and order. `coding-loop/FR-223` reorders them for the
  cache; see the design for the amendment.
- `run-fewer-quieter-gates-within-a-budget` (`testing/FR-1062`) makes a
  gate print only changed steps and name the full log. `testing/FR-1108`
  makes that the default for an agent, extends it to the hooks, the
  Gatehouse tasks and a plain `mix test`, deduplicates warnings, fixes
  what a failure keeps and balances the result against reopened logs.
- `report-every-failure-in-one-run` (a draft on `draft/stability`, not on
  this tree) writes one failure report per gate run with each failure's
  key, file, seed and class. `testing/FR-1108` renders from that report
  when it exists and adds no second file of failures.
- `hand-the-orchestrator-to-a-fresh-session` (`coding-loop/FR-198`)
  fires its hand-off on `due: compaction`, after the compaction.
  `coding-loop/FR-226` moves the trigger before it; the amendment is the
  SCR in that change (`scr/001-hand-off-before-compaction-not-after.md`).
- `keep-lanes-from-filling-the-disk` (`testing/FR-1059`) defines the
  `environment` outcome and exit 75 for a full disk, a read-only file
  system and Docker, and has the loop end such a run `waiting` without a
  repair. `converge-a-loop-host-in-one-command` (a draft on lane
  `loop-host`, not on this tree) adds `tools:` to `Gatehouse.Step` and
  the kind `tool`. `coding-loop/FR-224` adds `services:`, the hint for an
  agent's own commands, and what the wait becomes.
- `route-each-task-by-its-tier`, `route-turns-by-measured-results`
  and `route-each-task-to-the-cheapest-model-that-passes` choose the
  model and effort. This change spends fewer tokens at whatever model
  they choose and touches no choice.
- `pace-the-loop-to-a-weekly-budget-and-tune-it-live` and
  `drive-a-loop-from-a-chat-within-limits` (`coding-loop/FR-060` to
  `FR-064`) pace the week. `coding-loop/FR-225` bounds one task inside
  it.
- `hand-the-orchestrator-to-a-fresh-session` (`coding-loop/FR-198`,
  `FR-199`) hands the orchestrator's own session over by a brief. This
  change covers the loop's agents and the lanes.
- `queue-every-persons-decision-in-one-place` and
  `send-each-person-a-daily-digest` (`coding-loop/FR-178`) define what a
  person's queue and digest show. They get their text from the record
  where it exists and change nothing else.

## Non-Goals

- Cutting thinking. Reasoning is where a hard task is solved; effort
  stays the class entry's (`coding-loop/FR-165`) and no thinking cap is
  set.
- Blocking or rewriting an agent's text. The rule is a request, as every
  prompt is, so the control is the count, the practice file's before and
  after view and the budget; a denial hook cannot see prose before it is
  written.
- Choosing models, classes or the weekly pace. See the covered changes.
- A summary written by a model. The loop asks no model to summarise
  (`coding-loop/FR-033`); the human text is rendered from fields.
- Hiding a failure. A digest cuts length, never the `environment:` line,
  a failing test's key or the path of the full log.
- An orchestrator's own chat output and the dispatches of
  `route-each-task-to-the-cheapest-model-that-passes`. Its report to the
  owner is the owner's to read.
- Debugging the host on the agent's behalf. A missing tool or service is
  the host's to fix (`converge-a-loop-host-in-one-command`).
- Shipping or replacing a command-output proxy such as RTK. The repo does
  not carry one; `Gatehouse.DocsReads` only strips an `rtk` prefix. The
  digest of `testing/FR-1108` works with or without a proxy in front.
- New gates, or a change to what a gate checks. `testing/FR-1108` changes
  only how a gate's result is printed to an agent.
- Switching off the harness's compaction, or changing it for a person's
  interactive session. `coding-loop/FR-226` binds loop sessions and the
  orchestrator's hand-off point only, and leaves compaction on as a
  safety valve.
- Restating `--json-schema`, `--max-turns` and `--max-budget-usd`, which
  the runner already passes; `coding-loop/FR-227` builds on them.

## Metric

Nothing below is measured yet; the first 14 days after the first merge
of this change's tasks are compared with the 14 days before it, on the
same task classes, by `mix lagrange.loop metrics --compare`
(`coding-loop/FR-225`).

- Narration bytes per task, and the share of agents over the `narration`
  floor: not measured yet.
- Output tokens as a share of a task's weighted tokens: not measured yet.
- Weighted tokens per closed task by class: not measured yet.
- First-call cache-read share of a session: not measured yet.
- Tasks that ended `over_budget`, and the share of those that closed
  after `continue`: not measured yet.
- Tool-result bytes per gate run read by an agent: not measured yet;
  `testing/FR-1062` quotes about 48 KB for a full precommit log, which is
  the figure to beat, MEASURED 2026-11-05 there.
- Coder turns spent after an environment failure: not measured yet; the
  target is none.
- Full-log opens by agents, and repair rounds per failure: not measured
  yet; a rise in either after `testing/FR-1108` means the digest is too
  terse.
- Compactions per loop session, and sessions that ended at the context
  stop with a record: not measured yet; the target for compactions is
  none, since each one is an incident.
- Tokens per closed task and reviewer rejections by band of the session's
  peak context: not measured yet; the threshold is moved on these.
- Repairs that resumed a session and repairs that started fresh, with
  the tokens of each: not measured yet.
- Subagent spawns and subagent tokens per task, by class: not measured
  yet; the denials by the policy hook are counted beside them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-221`, `FR-222`, `FR-223`, `FR-224`,
  `FR-225`, `FR-226` and `FR-227`.
- `testing`: adds `testing/FR-1108`.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Prompt` (the quiet rule, the
  closing-note schema widened to the agent-written fields),
  `Lagrange.Loop.RolePrompt` (the stable part first),
  `Lagrange.Loop.Handoff` (built from the record), a new
  `Lagrange.Loop.Handoff.Record` and `Lagrange.Loop.Handoff.Render`, the
  runner's task budget and environment stop, `Lagrange.Loop.Status` and
  the `metrics` function (`--compare`), the repair path (resume or fresh),
  the agent CLI's tool list and a `PreToolUse` subagent hook, and the
  `loop:` keys `task_budget:`, `task_budget_factor:`, `stop_share:`,
  `compact_margin:`, `repair_resume_rounds:` and
  `roles: [ROLE: [subagents:]]`.
- `packages/gatehouse`: `Gatehouse.LaneReport` (the record's computed
  fields), a new `Gatehouse.Digest` and the ExUnit formatter behind it,
  `Gatehouse.Step` (`services:`) and the gate runner's service probe.
- `packages/gatehouse_openspec`: the `Gatehouse.OpenSpec.Sessions`
  ingest (the `narration` count), `Gatehouse.OpenSpec.Practices` (the
  seventh signal), `priv/claude_plugin/practices.tsv` (one row), a
  `PostToolUse` hook `environment-hint.sh` and its entry in
  `hooks/hooks.json`, the lane protocol and orchestrator skills.
- `ops`: a name-and-text check for the quiet rule across its three homes.
- `openspec/changes/archive/2026-11-23-hand-the-orchestrator-to-a-fresh-session/scr/`: one
  SCR, `001-hand-off-before-compaction-not-after.md`, amending the
  trigger of `coding-loop/FR-198`.
- `.gatehouse.exs`: `waste: [narration_bytes:]` and `digest: [bytes:]`.

## Consumers

- Every loop and lane of a product that installs the plugin. Cost: the
  record's `open` and `decisions` in short strings in place of a report;
  nothing else changes for an agent. Escape hatch: `digest: [bytes: 0]`
  turns the digest off, and a person's run (any actor but `agent`) is
  untouched.
- RESHER, axonn, Reelsberry: a product with its own loop settings gets
  task budgets by naming `task_budget:`; with none, a class has no budget
  until it has `min_sample` finished tasks, then three times its median.
