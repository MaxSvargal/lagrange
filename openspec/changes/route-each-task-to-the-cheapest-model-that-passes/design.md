## Context

An orchestrator in a chat dispatches subagents through the harness's
agent-spawning tool, whose input holds a `description`, a `prompt` and an
optional `model`. Without `model` the subagent uses its parent's. The
session ingest of `record-agent-work-in-one-event-shape` reads the
parent's and the subagent's transcripts and appends an `agent_usage`
event per agent with model, tokens, tool uses and first and last
timestamps, and an `agent_reliability` event with hand-back failure,
resumes, nudges, questions and stalls (`coding-loop/FR-168`,
`coding-loop/FR-170`). It stores no prompt, description or text
(`verification/FR-1128`). A maintenance draft is a planned draft with
`skip_specs: true`, `origin: agent`, `blast_radius: contained`, a
proposal and tasks, and no specs or contract (`verification/FR-1011`);
a person approves it, or a rule a person recorded does
(`approve-small-work-by-a-standing-rule`).

## Decisions

### D1. The table is a small tracked file and the only routing state

`ops/routing.tsv`: `class`, `model`, `effort`, `trial_model`, `since`,
`change` (the change that last set the row), tab-separated, one row per
class. The six classes and their initial rows: `merge` sonnet low,
`draft` sonnet medium, `gate_fix` sonnet medium, `implement` sonnet
medium, `design` opus high, `review` opus high. They are starting points
chosen so that no class starts on the costliest tier unless its work is
judgement; the review below moves them by data. A file that is absent
means these rows. `dispatch: [tiers:]` orders models from cheapest to
costliest (initial `haiku`, `sonnet`, `opus`); a model outside the list
is never compared, never refused, and counted `unranked`. Alternative:
rows in `.gatehouse.exs` (rejected: that file is a person's and read-only
to an agent, so a platform proposal could not be applied without a person
editing code-shaped settings; the table is data a draft changes).

### D2. The class travels in the description; the description is not stored

The orchestrator starts each dispatch's `description` with `[class: NAME]`
and, when it must run another model, adds `[override: KEY]`, `KEY` one of
`conflict_hard`, `risk`, `no_cheaper_tier`, `other`. The hook and the
ingest read only these two markers. The ingest finds the marker in the
parent's tool use that spawned the agent, keeps the class and override
key, and stores nothing else of the description. Alternative: a custom
field in the tool input (rejected: the harness defines the input shape).

### D3. The hook refuses a costlier or missing model, once, with the fix

`dispatch-model.sh` runs `PreToolUse` on the spawning tool. With a class
marker and no override it compares `model` with the row (or the trial
model on a trial dispatch) by `tiers:`: equal or cheaper passes; missing
or costlier is denied with one line, `fix: pass model "sonnet" for class
merge (mix gatehouse.dispatch merge)`. A refusal costs the orchestrator
one retry, and the inherited-model leak is the defect this change exists
for, which is why the hook denies where the waste hook of
`learn-agent-practices-from-run-metrics` only warns. With no marker the
dispatch passes with one line of additional context naming the classes,
and an `unclassified` count. With an override marker it passes and an
`override` count is kept. Any error in the hook passes the dispatch.
Alternative: warn only (rejected: a warning leaves the inheriting default
in force, which is how the owner's run spent its Opus tokens; recorded as
an open question).

### D4. The dispatch command is deterministic and records its choice

`mix gatehouse.dispatch CLASS` prints `model:` and `effort:` from the row.
When the row has a `trial_model`, the nth dispatch of that class since the
row's `since` date prints the trial model when `n mod trial_every == 0`
(initial 4), n counted from the `dispatch_choice` events the command
appends; it prints which it chose and why. The same events give the same
choice. Alternative: a random draw (rejected: not replayable).

### D5. Outcome is derived, then correctable

`failed`: the agent's hand-back failed or it did not finish
(`coding-loop/FR-170`). `rework`: it finished and the orchestrator sent it
back at least once (a resume or a nudge), or the orchestrator marked it.
`accepted`: the rest. `mix gatehouse.dispatch.mark AGENT OUTCOME --reason
KEY` appends an event; the latest mark wins; `KEY` is one of
`wrong_result`, `incomplete`, `conflict_left`, `style`, `other`. The
orchestrator marks a dispatch whose output it discarded and redid without
resuming it, which no transcript line shows. No free text is stored.

### D6. The review compares tiers and proposes one step

Over `window_days` (initial 28), per class and model, from `agent_usage`
events with that class: dispatches `n`, shares `accepted`, `rework` and
`failed`, median tokens in and out per dispatch, and list-price USD with
the price date. `bad` is `rework + failed`. With `min_sample` dispatches
(initial 8) at each tier compared, in this order of precedence per class:

1. `up`: the row's model has `bad` above `rework_ceiling` (initial 0.30)
   and a costlier tier exists: move the model up one tier, clear any trial.
2. `end_trial`: the row has a trial model with a sample and its accept
   share is below the row model's less `tolerance` (initial 0.10): clear
   the trial.
3. `adopt`: the trial model has a sample and its accept share is at least
   the row model's less `tolerance`: make the trial model the row's
   model, clear the trial.
4. `trial`: no trial, the row's model has a sample and `bad` at most
   `settle_ceiling` (initial 0.10), and a cheaper tier exists: set the
   next cheaper tier as `trial_model`.

`review` takes only `up`. A class with fewer than `min_sample` dispatches
at the tier in question prints `n of min_sample` and proposes nothing. A
trial is a measurement, not a move: the table keeps its default model
while the trial runs, which is why a move to a cheaper tier needs two
approvals (the trial, then the adoption) and each is a person's or a
rule's. Alternative: move down on one good window (rejected: the cheaper
tier has no samples yet, so the window says nothing about it).

### D7. A proposal is a maintenance draft with a move file

`--write` creates `openspec/changes/route-CLASS-KIND-YYYYMMDD/` with
`.openspec.yaml` (`schema: lagrange-minimal`, `status: draft`,
`skip_specs: true`, `origin: agent`, `blast_radius: contained`, no
`depends_on`), `proposal.md` (the figures of the window as a table, the
rule that fired, what moves, what could go wrong), `tasks.md` (one
attended task, `mix gatehouse.dispatch.apply NAME`, and the closing gate
run) and `routing-move.tsv` (class, kind, from, to, effort, the window
and a digest of the figures). It writes nothing else, commits nothing,
and writes at most one draft per class and two per run; an open draft for
a class suppresses another for it. Naming the digest lets `apply` and a
reader see which figures a move rests on.

### D8. Apply is the table's only writer

`mix gatehouse.dispatch.apply CHANGE` reads `routing-move.tsv`, refuses
unless the change's status is `approved` or `in-progress`, refuses when
the move's `from` is not the table's current value (the figures went
stale), refuses `GATEHOUSE_ACTOR` `agent` and `runner`, rewrites the one
row, appends a `routing_changed` event, and commits nothing. The
orchestrator may run it as a person-gated command once
`run-a-person-gated-command-after-a-chat-answer` lands (after the
person's answer or under a standing permission); until then a person
runs it. `ops/routing.tsv` is a protected path of the contract guard, so
an agent's direct edit is refused.

## Risks / Trade-offs

- **A thin sample moves a tier.** `min_sample` and the two-step trial
  bound it; a window under the sample prints no proposal.
- **Outcome is partly the orchestrator's word.** A mark is an event with
  a closed reason; a dispatch whose output was redone but never marked
  counts accepted. The review's risk is a cheaper tier that looks better
  than it is, which the next window's `up` rule catches.
- **The marker is forgotten.** The dispatch passes and an `unclassified`
  count shows it in the review; the skill states the marker in the
  dispatch template.
- **The hook refuses a legitimate costlier dispatch.** `[override: KEY]`
  passes it and is counted.

## Enforcement

`coding-loop/FR-200` to `FR-203` are tested in
`packages/gatehouse_openspec/test/gatehouse/open_spec/dispatch_test.exs`
over fixture event files and fixture tables, in
`test/claude_plugin_dispatch_test.exs` for the hook through the plugin
harness, and in `ops/test/orchestrator_skill_names_test.exs` for the task
names.

## Open Questions

None blocking. Noted for the person:

- The six initial rows, `tiers:` and the thresholds are starting values,
  not findings; the first four weeks of events are the baseline.
- The hook denies a costlier dispatch (D3). If a deny is too strict for
  how the orchestrator works, the person may ask for a warning instead;
  the decision is reversible by one hook flag.
