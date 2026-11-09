## Why

In the owner's run of 2026-11-06 and 2026-11-07 (weekly token limit at
90%), four habits of the agents cost tokens without helping the work:

- After a context compaction the orchestrator read five whole scripts and
  a large hook again.
- Subagent reports ran long, and the orchestrator carried each of them in
  its context for the rest of the session.
- Gates and long tests ran in the foreground and were polled.
- Opus subagents did mechanical work (the subject of the sibling draft
  `route-each-task-to-the-cheapest-model-that-passes`).

These are the owner's observations from one run, not measurements. The
platform already records what would measure them: the transcript ingest
of `record-agent-work-in-one-event-shape` counts tokens, tool uses,
waits and reliability per agent (`coding-loop/FR-168`, `FR-170`), and
`count-every-refusal-an-agent-meets` counts refusals. Neither counts a
call that succeeded and was wasteful: a whole file read when a part would
do, a read repeated, a result of hundreds of kilobytes, a poll loop, a
long foreground command. And what the platform does know, it does not
teach: the rules that would prevent the habits live in memory files and
chat corrections, which no later agent is guaranteed to read, and
nothing says whether a rule once written changed anything.

The owner's request of 2026-11-07: "make proposals into the platform so
the platform learns and develops itself from experience and metrics".
`learn-from-each-incident` gives the platform a lesson pipeline for gate
failures, deploys and review corrections. This draft, the third of three,
feeds it the one source it lacks, the agents' own waste, and gives the
resulting lessons a place to land that every agent reads and a measure of
whether they worked.

## What Changes

- **Waste signals from the transcripts** (`coding-loop/FR-204`). The
  session ingest gains six signals, `whole_read`, `reread`,
  `big_result`, `long_report`, `poll` and `slow_foreground`, each with a
  floor in `.gatehouse.exs`, and appends one `agent_waste` event per
  agent that crossed any floor. The event holds counts and the existing
  class and model, never a path, command or text.
- **A warning at the moment of waste** (`verification/FR-1143`). A
  `PreToolUse` hook on `Read` and `Bash` adds one line of context when
  the call is about to be one of the signals, once per target per
  session. It never blocks.
- **A practice file the platform owns** (`coding-loop/FR-205`).
  `practices.tsv` in the plugin holds up to twelve short practices, each
  naming the signal that measures it, under a version number.
  `mix gatehouse.practices` prints the block; the lane protocol skill's
  copy and the orchestrator's dispatch template carry it, so every loop
  session and every dispatched subagent gets it. `mix
  gatehouse.practices.effect` says whether the signal fell after a
  practice appeared.
- **Waste becomes lessons with evidence** (`verification/FR-1144`). The
  ingest appends `waste` rows to the lesson journal of
  `learn-from-each-incident`; `mix gatehouse.practices.propose` promotes
  a signal that reaches a share of the window's agents and, with
  `--write`, turns it into a maintenance draft whose proposal carries the
  metric evidence. A practice that did not move its signal is flagged,
  and its draft proposes a check instead of more prose.

## Non-Goals

- Blocking or rewriting an agent's call. Waste is a cost, not a harm; the
  hook warns, as the dispatch hook of
  `route-each-task-to-the-cheapest-model-that-passes` does, and the
  denial hooks of the plugin stay for refusals that
  `count-every-refusal-an-agent-meets` already counts.
- Judging an agent's output. Quality is the outcome of
  `route-each-task-to-the-cheapest-model-that-passes` (`coding-loop/FR-202`) and the review
  dispositions of `coding-loop/FR-171`; this draft counts cost shapes.
- Storing what an agent read, ran or wrote. `verification/FR-1128` holds:
  counts only, hashes in memory during one ingest, none stored.
- Per-person or per-model rankings. Signals attach to a class and a model
  the way `agent_usage` does, to find where a practice is needed.
- A learned or self-editing practice file. A person approves each change
  to the file and to the floors, or a standing rule they recorded does.
- Product-specific practices. A product's own habits are its own lessons
  ledger; the platform file carries only what every agent needs.
- Putting practices into `mix gatehouse.brief --change`. That task lives
  in `packages/gatehouse`, which cannot read a plugin file; the skill and
  the dispatch template carry the block (open question in the design).

## Metric

- Share of agents with at least one `whole_read`, `reread`, `poll` or
  `slow_foreground` signal, per week: not measured yet; the first four
  weeks are the baseline, and a practice's target is that its own
  signal's share falls by half within four weeks of its `since` date.
- Median `long_report` bytes of subagents: not measured yet; floor 4000.
- Warned calls that still ended as the signal (`waste_warned` followed by
  `agent_waste` for the same signal in one agent): not measured yet; the
  report prints it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-204` and `coding-loop/FR-205`.
- `verification`: adds `verification/FR-1143` and `verification/FR-1144`.

## Impact

- `packages/gatehouse_openspec`: the `Gatehouse.OpenSpec.Sessions` ingest
  and a new `Gatehouse.OpenSpec.Waste` (signals, floors, event);
  `Gatehouse.OpenSpec.Practices` (the file, the block, the generated
  copies, the check, the effect) with tasks `mix gatehouse.practices`
  and `mix gatehouse.practices.effect`; a `PreToolUse` hook
  `waste-warn.sh` and its entry in `hooks/hooks.json`; the plugin file
  `priv/claude_plugin/practices.tsv` (new, protected); the generated
  `references/practices.md` of the lane protocol skill; the orchestrator
  skill's `references/lanes.md`; `.gatehouse.exs` key `waste: [...]`.
- `gatehouse_openspec` also: `mix gatehouse.practices.propose` and the
  evidence writer.
- `lagrange_gen`: `mix lagrange.lessons` skips journal rows whose source
  is `waste` (a one-line rule in its promotion).
- `openspec/lessons.tsv` (a product opts in as in `learn-from-each-incident`).

## Consumers

- Every agent session of a product that installs the plugin. Cost: one
  warning line per wasteful call, once per target. Escape hatch:
  `waste: [warn: false]` in `.gatehouse.exs` silences the hook; the ingest
  and the journal rows follow the lessons ledger's opt-in (no
  `openspec/lessons.tsv`, no rows).
- RESHER, axonn, Reelsberry: the practice file arrives with the plugin.
