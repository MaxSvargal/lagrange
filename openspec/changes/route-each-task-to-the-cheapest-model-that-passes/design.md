## Context

An orchestrator in a chat dispatches subagents through the harness's
agent-spawning tool, whose input holds a `description`, a `prompt` and an
optional `model`. Without `model` the subagent uses its parent's. The
session ingest of `record-agent-work-in-one-event-shape` reads the
parent's and the subagent's transcripts and appends an `agent_usage`
event per agent with model, tokens, tool uses and timestamps, and an
`agent_reliability` event with hand-back failure, resumes, nudges,
questions and stalls (`coding-loop/FR-168`, `coding-loop/FR-170`). It
stores no prompt, description or text (`verification/FR-1128`).

Two approved changes carry the machinery this draft reuses:

- `pick-the-model-and-effort-by-task-class`: the class table
  `loop: [models: [classes: [NAME: [model:, effort:, radii:]]]]`
  (`coding-loop/FR-165`), its config-load validation, `status` per
  class (`coding-loop/FR-166`).
- `route-turns-by-measured-results`: the cell and arm table
  (`coding-loop/FR-172`), the pure choice `Lagrange.Loop.Route.choose/2`
  with a fixed exploration cadence and a margin (`coding-loop/FR-173`),
  and the `status` and `metrics` rows (`coding-loop/FR-174`).

## Decisions

### D1. Dispatch classes ride the class table with `radii: []`

`radii:` says in which blast radii a class entry applies to a loop task.
An empty list means no loop task ever resolves to the entry, and the
reviewer-model refusal of `coding-loop/FR-165` (which checks the radii
listed) has nothing to refuse. So the orchestrator's classes need no
second table and no change to `coding-loop/FR-165`; the entry is edited
as any class entry is. A class without a key is unrouted: the command
says so and the session's own model applies. Alternative: a second file
`ops/routing.tsv` (rejected by review: two tables for one decision, and
a second approval path for one of them).

### D2. The shipped entries are the mechanical classes only

`merge`, `draft` and `gate_fix` are the dispatches where the owner saw
Opus doing mechanical work. `implement` varies by task, and `design` and
`review` are judgement; routing them cheaper is a person's decision once
the table shows a cheaper arm holds. Their keys are absent, so a call for
them is `unrouted`.

### D3. The class travels in the description; the description is not stored

The orchestrator starts each dispatch's `description` with
`[class: NAME]`. The hook and the ingest read only this marker. The
ingest finds it in the parent's tool use that spawned the agent and
keeps the class, and nothing else of the description. Alternative: a
custom field in the tool input (rejected: the harness defines the input
shape).

### D4. The command asks the choice of `coding-loop/FR-173`

`mix lagrange.loop dispatch CLASS` builds the cell (role `dispatch`, no
blast radius, class), the eligible arms (the entry's model first, then
`route: [dispatch_arms: [CLASS: [...]]]`, provider kind `claude_cli`),
calls `Lagrange.Loop.Route.choose/2` and prints the arm with its step.
With no `dispatch_arms:` there is one arm and the step is `placement`; a
person adds a second arm to start a measured comparison, which is the
deliberate act that makes the router explore it. A `critical` radius uses
the coder entry of `coding-loop/FR-022` and never explores, as
`coding-loop/FR-165` says for a task. The command lives in the loop's CLI
(`mix lagrange.loop`), with the router, not in the plugin.

### D5. The hook warns, with no override

The hook reads the entries and arms from a settings copy exported by
`session-start.sh` (the pattern of `hand-the-orchestrator-to-a-fresh-session`
D5), so no Elixir starts on a tool call. A missing or off-table model gets
one line with the fix. It never denies and has no override marker: a
refusal would cost a retry for a call that may be right, and a costlier
model shows in the weekly table as a higher cost per accepted dispatch.
An exploration arm is on the arm list, so the hook does not warn about
it.

### D6. Outcome is derived, then correctable

`failed`: the agent's hand-back failed or it did not finish
(`coding-loop/FR-170`). `rework`: it finished and the orchestrator sent
it back at least once (a resume or a nudge). `accepted`: the rest.
`mix gatehouse.dispatch.mark` appends a mark with a closed reason key; the
latest mark wins. The orchestrator marks a dispatch whose output it
discarded and redid without resuming it, which no transcript line shows.
No free text is stored.

### D7. A dispatch is a finished task of the same table

`coding-loop/FR-172` counts a finished task per cell and arm and divides
the arm's spend by its accepted tasks. A classified dispatch with an
outcome is such a task: accepted when its outcome is `accepted`, charged
its weighted tokens either way. Fields that need a reviewer or a repair
loop (`repairs per task`, `reviewer rejections per task`) have no meaning
for a dispatch and show `-`. The first-pass share is the accepted share.
The router reads the dispatch cell like any other, so exploration, the
margin and the replay property are `coding-loop/FR-173`'s.

## Starting values

These are starting guesses, not measurements. Each is to be replaced by
the first measured week (rows in `docs/agents/measurements.md` marked
`MEASURED <date>`), and none is a claim about cost.

| Value | Starting guess | Where it is set |
|---|---|---|
| Entries for `merge`, `draft`, `gate_fix` | the cheapest model the `contained` radius names; effort low for `merge`, medium for the other two | loop settings |
| `dispatch_arms:` | empty, so no comparison runs until a person lists a second arm | loop settings |
| `explore_share`, `margin`, `min_sample`, `window` | the defaults of `coding-loop/FR-173` and `FR-172` (0.1, 0.10, 8, 30) | `route-turns-by-measured-results` |
| The six class names | the dispatch kinds seen in one run | this spec |
| The outcome rule (a resume or nudge is `rework`) | one resume | this spec |

## Risks / Trade-offs

- **Outcome is partly the orchestrator's word.** A mark is an event with
  a closed reason; a dispatch whose output was redone but never marked
  counts accepted, so a cheaper arm can look better than it is. The next
  window's figures show it, and `route-turns-by-measured-results` charges
  nothing extra for it; a person reads the table.
- **The marker is forgotten.** The dispatch passes with a reminder and an
  `unclassified` count shows in the baseline.
- **A thin sample.** `min_sample` of `coding-loop/FR-172` keeps an arm
  unmeasured, and an unmeasured arm is explored, never preferred.
- **The router's pieces are not on this tree yet.** `coding-loop/FR-165`
  and `coding-loop/FR-172` to `FR-174` land with their changes; the tests
  here run against them at the trial merge.

## Enforcement

`coding-loop/FR-200` and `FR-203` are tested in
`packages/lagrange_loop/test/lagrange/loop/dispatch_test.exs` and
`route_dispatch_test.exs` over fixture events; `FR-201` through the
plugin harness in `packages/gatehouse_openspec/test/claude_plugin_dispatch_test.exs`;
`FR-202` in `.../gatehouse/open_spec/dispatch_ingest_test.exs`; the task
names in `ops/test/orchestrator_skill_names_test.exs`.

## Open Questions

None blocking. Noted for the person:

- The six names and the shipped entries are guesses (Starting values).
- Whether the arm list for a class should be learned from the models the
  settings name, instead of listed by a person in `dispatch_arms:`; the
  list keeps exploration a deliberate act.
