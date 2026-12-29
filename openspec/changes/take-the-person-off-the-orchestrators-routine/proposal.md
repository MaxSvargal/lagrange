## Why

The person still does the orchestrators' routine work by hand. The nudges are mostly gone: in the person's Claude Code transcripts, bare "continue / yes / status" messages fell from 147 in August to 4 in December, after the background inbox wait and the Stop hook (`coding-loop/FR-1618`). What remains is work an orchestrator can do itself. The person's 272 messages to the Lagrange, RESHER, Axonn and Reelsberry orchestrators from 2026-11-25 to 2026-12-05 contain four kinds of it:

1. **The person acts as the look-ahead.** Without any landing in between, the person asked "any proposals for improvement, optimisation, speed-up, automation?" on 2026-12-04 at 08:21 and 18:53 and on 12-05 at 04:02. They asked "how efficient is the work, can it go faster?" at 04:48 and 14:07, "can we run more in parallel?" at 15:22, 19:44 and on 12-05 at 03:29, and "why so long / what about prepush?" at 05:22 and 15:15 and on 12-05 at 07:22 and 09:33. The skill's proactive pass runs only after a landing, digest, hand-back or staging deploy (`lagrange@0d4a42edf5:packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md:242`, "Proactive pass"). A three-hour prepush lands nothing, so the pass never runs during the very stretch the person keeps asking about.
2. **The person grants autonomy by hand.** On 2026-12-03 18:38 and 12-04 19:31 the person had to write "make an optimistic 12-hour plan and keep to it, work autonomously, I went to sleep". A rolling plan with no person present should be the default.
3. **A directive does not stick.** On 12-04 14:14: "Tenth time I ask: make the checks fully asynchronous to development". The correction became a lesson row, but nothing tracks it to a change that delivers it, or tells the person where that change stands.
4. **Reports go unread.** On 12-04 19:31: "no need to write reports, nobody will read them". Every turn's report repeats the full state, and the person reads it only when they come back with a question.

The orchestrator is the operator's permanent window into a product: the operator sets work through it, and it manages the autonomous loop. Every operator has one, so it has to see ahead like a judge on its own, and the routine that needs no judgement belongs in the loop, not in the orchestrator's turns.

## What Changes

- **`coding-loop/FR-2039`: the loop writes the vitals on a clock and on long waits; the orchestrator acts on them.** Each window (default 60 minutes), and whenever a wait passes its expected duration (a prepush past its median, a lane past its estimate), the watch appends a `vitals` entry, with no model call. It covers:
  - idle capacity: the host's load over its cores, free check seats, and the lane cap against `metrics --autonomy` (`coding-loop/FR-887`);
  - the longest wait and its cause;
  - the parallelism headroom;
  - the repeated shapes in `ledger repeats`.

  The orchestrator's next turn starts what the entry lists and turns the rest into drafts. The answers to "can it go faster, can more run in parallel, why is this slow, what do you propose" are in the digest before the person asks.
- **`coding-loop/FR-2040`: a rolling plan is the default.** The orchestrator keeps `plan` items (`coding-loop/FR-876`) covering the next 12 hours at all times and rewrites them each window. When the person has made no act for a window, the orchestrator treats the session as unattended, keeps to the plan, and writes no chat report.
- **`coding-loop/FR-2041`: a digest to read when you want it; a push only for a question.** State lives in one digest refreshed each window: the check-in (`coding-loop/FR-2037`), vitals, plan, queue, open tails and the estimate to a green base and to a staging deploy. One command prints it. A chat report is written only when it holds a question or a block, and only then does a push notification go out, batched with every other open question.
- **`coding-loop/FR-2042`: a repeated directive becomes a tracked item.** A steering instruction from the person is recorded as a directive with an owner change and a done criterion. When the same directive arrives again, an item opens, `directive repeated: N times, owner CHANGE, state`. The orchestrator's answer gives the owner change's state and the evidence for it, not a restatement of intent.
- **Strategy and drift belong to the operator.** Each operator's strategy, the channel for strategic tasks, the drift check and the fleet read are the change `keep-each-operators-strategy-and-catch-drift`. An operator may add the optional strategist tool, `offer-operators-an-optional-strategist`. This change makes each orchestrator see ahead with neither.

## Non-Goals

- The operator's strategy and the drift check (`keep-each-operators-strategy-and-catch-drift`), and the optional strategist (`offer-operators-an-optional-strategist`).
- Taking any decision outside a standing grant, or changing what the grants say.
- A new notification transport. The harness's push and the inbox serve.
- Changing the steward's rule answers (`let-the-steward-answer-the-common-asks`, `make-the-steward-act-or-say-why`).
- Production deploys, credentials, and any host this change does not name.

## Assumptions

Within the clarification budget of 3:

1. The window is 60 minutes, and the "long wait" bound is the median duration of that wait kind over 7 days.
2. "Unattended" means no person act (`log --person`) for one window. Any person message ends it at once.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2039` to `coding-loop/FR-2042` (added).

## Metric

- The person's routine messages to orchestrators per day: questions about efficiency, parallelism, a slow wait or "any proposals", repeated directives, and autonomy instructions. Baseline: about 6 a day from 2026-12-03 to 2026-12-05 (the 16 such messages quoted in Why, over 2.5 days). Target: 1 or fewer. Falsified by a 7-day window after landing with more than 2 a day.

## Evidence

- The person's messages are quoted with their timestamps in Why. They come from the person's local Claude Code transcripts, the sessions in `.claude/worktrees/*orchestrator-continue*`, from 2026-11-25 to 2026-12-05.
- Nudges by month (bare continue/yes, status polls, try again): Aug 147/73/21, Sep 122/24/22, Oct 18/12/1, Nov 10/12/0, Dec 4/4/0.
- 3119 context compactions across all sessions. The digest and the plan ledger survive a compaction; a chat report does not.

## Impact

- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md` ("The cycle", "Proactive pass", "Asking the operator"), `references/pacing.md`.
- `packages/lagrange_loop`: the `vitals` entry written by the watch, a digest command beside `checkin`, a `directive` ledger kind with repeat detection.

## Consumers

- The Lagrange orchestrator and the RESHER orchestrator on 217, and the Axonn/Reelsberry orchestrator, all three named in the Why messages.
