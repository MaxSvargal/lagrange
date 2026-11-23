## Why

The owner asked on 2026-11-23 for an orchestrator that plans, reviews and
plans again in a cycle, and never stands still:

> I think the orchestrator skill should ask it to plan the work for the
> next 4 hours, and after 4 hours to run a retrospective and a state
> review, then plan the next 4 hours again, in a cycle. The orchestrator
> must never idle: it always has to keep feeding the furnace of the
> product it runs in. Infrastructure and system problems run in parallel
> with the platform. Both the development cycle and the orchestrator
> itself need a dense load. Do we need a mechanism that reminds the
> orchestrator of this?

and, the same day, on the length of a window:

> Our loops already are a Ralph loop, and the orchestrator is the
> operator's only window; it is compacted very rarely and that is
> acceptable. What matters is kept in the artifacts and the memory of the
> loops and of the orchestrator anyway. The length of the window does not
> matter much, it is what suits the operator. By default I would set
> about 200000 to 250000 Claude tokens, after which the context may be
> compacted. The harness may differ, so let the user set it, but orient
> the system on 200k.

(Translated from Russian.)

What the platform has, read on the base of this change (`a2ed75e77`);
the paths and lines are in `## Evidence`:

- **Nothing wakes the orchestrator.** The skill's cycle waits with `inbox
  --for orchestrator --wait 600` and then says: "With no background
  commands, wait between turns"
  (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md:92`). A turn that ends without a running wait
  leaves the session asleep until the operator writes. A line of the skill
  cannot fire later: the session acts only when it is invoked.
- **The rule exists without a mechanism.** `coding-loop/FR-700`
  (`keep-the-orchestrator-working-beside-its-operator`, approved) says the
  cycle never idles while work exists. No requirement says what
  re-invokes the session or when it plans.
- **No plan horizon and no review.** The ledger has `plan` entries
  (`coding-loop/FR-196`), but nothing groups them into a period, and
  nothing compares a period's plan with what landed. Lessons and drafts
  come from single landings (the proactive pass), not from a review of a
  period.
- **The fuel runs out before anyone sees it.** The loop raises an item
  only once the work has already stopped: the digest when nothing can
  start, the idle host behind asks after 30 minutes
  (`notice-a-loop-host-idle-behind-asks`, `coding-loop/FR-431`), a seat
  under target after 30 minutes (`keep-each-seat-full-of-coding-sessions`,
  `coding-loop/FR-564`). On 2026-11-14 the host ran for hours at a load
  of about 5 on 16 cores behind one unanswered question
  (`notice-a-loop-host-idle-behind-asks`, Why). Nothing warns while there
  are still hours of work queued and the question that refills the queue
  could still be asked in time.
- **The session's end is a hand-off, not a review.** `coding-loop/FR-198`
  and `FR-199` hand the session to a fresh one at `due: context` (default
  250000 tokens) or after 5 landings, and `coding-loop/FR-226` says the
  orchestrator hands off before the client compacts. The owner's words
  above make the orchestrator one window that may compact. The owner
  approved the fix the same day: `hand-the-orchestrator-to-a-fresh-session`
  SCR-004 and `keep-loop-agents-silent-until-the-handoff` SCR-001 turn the
  triggers off by default and hand off only on the operator's request
  (design D7).

## What Changes

- **The orchestrator works in windows** (`coding-loop/FR-753`). A window
  opens with a plan and closes with a review. Its size is the growth of
  the session's context since it opened, `loop: [orchestrator: [window:
  [tokens: 200_000]]]`, set by the operator for their harness; a
  compaction before that size closes the window late. `mix lagrange.loop
  window --check` answers `due: window` or `due: none` with the figures,
  and the plugin hook raises it in the session, once per window.
- **A window's review is computed, then judged** (`coding-loop/FR-754`).
  `window close` reads the store and prints, for the window: landings,
  task commits and starts, parks by cause, orchestrator items decided and
  their median age, person items waiting with the oldest age, and the
  window's `plan` entries done and open. It records the figures and opens
  the next window. The orchestrator adds the causes: a lesson row or a
  draft per miss. The brief shows the open window and the last review.
- **The loop warns while there is still fuel** (`coding-loop/FR-755`).
  The watch computes each repository's runway, the hours of startable
  work its lanes hold at the measured task time, and keeps one
  orchestrator item `runway` while it is under `loop: [orchestrator:
  [runway_hours: 4]]`. The item names what would refill it: drafts
  awaiting approval and the person items whose answers start the most
  tasks. It closes itself when the runway is back.
- **The skill plans, reviews and never sleeps** (`coding-loop/FR-756`).
  At a window's open the orchestrator writes `plan` entries for the next
  `runway_hours` across every repository it drives and both lane kinds of
  `coding-loop/FR-211`, and puts to the person in the same turn the
  questions that work will need. At `due: window` it closes the window and
  plans the next one in the same turn and keeps the session. Each plan
  entry names an outcome, the plan names what is most likely to stop each
  stream, and over the weekly pace it holds only priority 1 and 2 work.
  In loop mode no turn ends without a background `inbox --for orchestrator
  --wait` running, so the next item, the runway item or the wait's
  timeout re-invokes the session. A plugin `Stop` hook is the reminder:
  a turn about to end with no live wait is stopped once with the
  instruction to start it, and a turn that still ends asleep is counted.

- **A window's review pairs throughput with its costs and holds the
  loop to objectives** (`coding-loop/FR-757`). Beside the landings the
  review shows reverts and send-backs, the open changes, busy lanes and
  median change hours, and how many of the last review's drafts were
  followed up. Each objective of `loop: [orchestrator: [objectives:
  [item_age_minutes: 10, runway_low_minutes: 0]]]` is met or missed; a
  miss marks the next window `reliability`, and the skill plans hardening
  first in it. The skill plans no new start that adds to a queue past its
  objective, so the person, the reviewer and the gate seat keep slack.

## Non-Goals

- A clock in hours for the window. The owner set the window in tokens;
  the 4 hours of the first message are the plan's horizon
  (`runway_hours`), not the window.
- A second orchestrator, a headless one or a timer on the host that
  starts a session. The orchestrator stays the operator's only window.
- New refill actions in the loop. The runway item names decisions; the
  steward's refill pass (`coding-loop/FR-563`) and the orchestrator take
  them.
- Moving the loop's own sessions to windows. Coder sessions keep
  `coding-loop/FR-226`.
- Measuring the session's spend. `count-each-call-once-against-the-session-spend`
  owns it; the review shows it once that change records it.
- A new ledger kind. A window's plan is the `plan` entries written while it
  is open; its figures are events.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-753` to `coding-loop/FR-757`.

## Metric

- Runway-low minutes per repository per day: minutes the `runway` item
  is open. Not measured yet: the first week after task 3.1 sets the
  baseline. Target 0 on a day with approved work left.
- Plan hit rate per window: `plan` entries done at close over those
  written in the window, from the window events. No target until four
  weeks of figures exist; the weekly report shows it.
- Median age of an orchestrator item when decided. Not measured yet;
  target under one `inbox --wait` timeout (600 s) once the background wait
  holds, falsified by a week over it.
- Sessions asleep while orchestrator items waited: turns that ended with
  no background wait running, counted by the hook (task 4.2). Target 0.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Orchestrator` (window open,
  check and close, the review figures), `Lagrange.Loop.ClientHandoff` (the
  reported context size it already reads), `Lagrange.Loop.Watch` (the
  runway and its item), `Lagrange.Loop.Inbox` (the `runway` item, the wait marker),
  `Lagrange.Loop.Config` (`orchestrator: [window: [tokens:],
  runway_hours:]`), the `window` command of `mix lagrange.loop` and its MCP
  tool, the brief's window line.
- `packages/gatehouse_openspec`: `priv/claude_plugin/scripts/orchestrator-handoff.sh`
  (the window trigger), a new `Stop` hook script and its entry in
  `priv/claude_plugin/hooks/hooks.json`, the orchestrator skill's
  `SKILL.md`, `references/handoff.md`, `references/tools.md`.
- `ops` (app `lagrange_ops`): `test/orchestrator_skill_names_test.exs`
  (the new tool name).

## Consumers

- Every person who drives a project's loop from a chat: the session keeps
  one window and plans and reviews in it. Cost: none to adopt.
  `window: [tokens: nil]` turns windows off; `runway_hours: nil` turns the
  runway item off.
- RESHER, axonn, Reelsberry: the runway item appears in their loops'
  orchestrator inbox; nothing in a product changes.

## Evidence

- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md:92`:
  "With no background commands, wait between turns".
- `packages/lagrange_loop/lib/lagrange/loop/config.ex:163`:
  `@handoff [on_compaction: true, context_tokens: 250_000, landings: 5]`.
- `packages/gatehouse_openspec/priv/claude_plugin/scripts/orchestrator-handoff.sh`:
  the hook already reads the session's context size from the transcript.
- `openspec/changes/keep-the-orchestrator-working-beside-its-operator/proposal.md`,
  `coding-loop/FR-700`.
- `openspec/changes/notice-a-loop-host-idle-behind-asks/proposal.md`, Why
  (2026-11-14).
- `openspec/changes/hand-the-orchestrator-to-a-fresh-session/specs/coding-loop/spec.md`,
  `coding-loop/FR-198`, `FR-199`;
  `openspec/changes/keep-loop-agents-silent-until-the-handoff/specs/coding-loop/spec.md`,
  `coding-loop/FR-226`.
