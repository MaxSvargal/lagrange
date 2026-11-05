## Why

Agent work is recorded in five places with five shapes, and none of
them can answer which lane, change, task, actor or model a cost or a
failure belongs to. MEASURED 2026-11-06 on the Lagrange checkout:

- The catch ledger holds 64,018 rows over 9 days with time, gate, step,
  status, seconds and a short sha; no branch, change or actor. 4,720 of
  its rows carry a free-text message in a seventh column.
- The friction ledger holds 2 rows, both from a smoke test; the verdict
  record holds 3, whose findings are raw error text and stack traces.
- The loop records turns with model, effort, tokens and cost in
  Postgres, but no loop has run here: 0 rows.
- 1,726 subagent transcripts carry per-message token usage, model,
  branch and working directory, and nothing reads them. Orchestrator
  and subagent spend, most of the spend, is invisible.
- Nothing records how long an agent waited on the heavy-run lock, the
  landing queue or a person, nor how often a lane had to be resumed,
  nudged, or asked a question it was told not to ask.

Without one shape the weekly report of
`report-cost-speed-and-quality-each-week` would join five formats by
time and guess the rest.

## What Changes

- **One event envelope.** Every gatehouse writer also appends one JSON
  line to `<git-common-dir>/gatehouse/events.jsonl` with `at`, `repo`,
  `lane`, `change`, `task`, `actor` (`person`, `orchestrator`,
  `subagent`, `loop`, `unknown`), `model`, `effort`, `sha`, `kind` and
  `source`, unknown values null. Context comes from `GATEHOUSE_*`
  variables, then the lane context file, then git
  (`verification/FR-1127`). The existing ledgers keep their formats and
  readers.
- **Data hygiene by construction.** No free text in an event: a finding
  becomes its step and a signature hash. Test rows are marked, smoke
  rows are excluded by an append-only exclusion event, and raw rows
  older than 180 days fold into weekly aggregates
  (`verification/FR-1128`).
- **A one-time import** of the catch ledger, friction ledger and
  verdict record, idempotent, dropping message text
  (`verification/FR-1129`).
- **Session usage.** `mix gatehouse.sessions ingest` reads orchestrator
  and subagent transcripts of this repository, dedupes usage by message
  id, prices it from a table in `.gatehouse.exs` and appends one
  `agent_usage` event per agent, idempotent by agent and message count
  (`coding-loop/FR-168`).
- **Waits** on the heavy-run lock, the landing queue and a person, as
  `wait` events (`coding-loop/FR-169`).
- **Reliability** per agent, derived from the same transcripts:
  hand-back failures, resumes, nudges, questions asked under a
  never-ask brief, stalls (`coding-loop/FR-170`).
- **Review findings with a disposition**, confirmed or dismissed, keyed
  without message text (`coding-loop/FR-171`).

## Non-Goals

- The weekly report, targets and attribution of defects:
  `report-cost-speed-and-quality-each-week`.
- The flake ledger and quarantine rules:
  `keep-one-flake-ledger-and-owned-quarantines`.
- Changing the formats of `ledger.tsv`, `friction.tsv` or
  `verdicts.jsonl`, or retiring them. Their readers
  (`verification/FR-079`, `FR-1107`, `testing/FR-1033`) are unchanged.
- Storing a prompt, message, command, tool input, finding text or a
  person's name anywhere.
- A hosted store or a dashboard. The file is local and shared by the
  worktrees of one checkout, like the catch ledger.
- The loop's own Postgres events (`coding-loop/FR-023`): the runner
  also appends envelope rows, it does not move its events.

## Metric

- Share of events with a non-null `lane`: 0% of today's 64,018 catch
  rows; target 95% of events written after this lands on a lane.
- Share with `actor` `unknown`: target 5% or less.
- Subagent spend visible: 0 of 1,726 transcripts read today; target
  every transcript of this repository within one ingest.
- Free-text bytes in the event file: target 0, checked by the property
  of `verification/FR-1128/S2`.

## Risks and open questions

- **Q1. How is the actor known when no lane file exists?** Recommended:
  `GATEHOUSE_ACTOR` first; a lane context file names `subagent` or
  `loop`; otherwise `CLAUDECODE=1` in the environment means
  `orchestrator` and its absence means `person`, recorded with `ctx:
  inferred` so the report can show how much is inferred. A subagent
  working without `lane.start` is then counted as the orchestrator; the
  inferred share makes that visible.
- **Q2. Read transcripts, or add a `SubagentStop` hook?** Recommended:
  read them. The files exist for every session already, a reader is
  idempotent and catches up after a crash, and a hook sees only what the
  harness passes it. A hook that calls the ingest is an optional
  speed-up, not a source.
- **Q3. Where do prices come from?** Recommended: a `prices:` table in
  the repository's `.gatehouse.exs`, list price per million tokens per
  kind (input, cache write, cache read, output), with the date it was
  copied. `gatehouse` must not depend on `lagrange_model_access`, whose
  estimates (`name-an-estimated-model-price`) serve billing. An unpriced
  model is priced null and counted as unpriced, never guessed.
- **Q4. Plan seats show list price, not what was paid.** Recommended:
  report list-price USD and tokens side by side, and say so in the
  report header. A plan's weekly allowance is the loop's business
  (`coding-loop/FR-060`).
- **Q5. Retention.** Recommended: raw events 180 days, then weekly
  aggregates kept forever. Transcripts are the harness's and it deletes
  them after its cleanup period, so the ingest must run at least weekly;
  the weekly report runs it first.
- Risk: the transcript format belongs to the harness. A field the reader
  cannot find leaves the figure null and counts the file in a
  `sessions_unparsed` total, which the report's data-quality line shows.
- Risk: several writers run at once from different worktrees. Each
  append is one write of one line under 4 KiB with `O_APPEND`, which
  POSIX keeps whole; the import and compaction take the file lock.
- Risk: `start-and-hand-back-a-lane-by-command`,
  `land-every-lane-through-one-queue` and
  `queue-every-persons-decision-in-one-place` live on lane branches. The
  writers for the lane file, the landing queue and person items are
  separate tasks that wait for those to land; the envelope works
  without them, with null fields.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1127` to `verification/FR-1129`.
- `coding-loop`: adds `coding-loop/FR-168` to `coding-loop/FR-171`.

## Impact

- `gatehouse`: `Gatehouse.Events` and `mix gatehouse.events` (new),
  `Gatehouse.Catches`, `Gatehouse.HeavyRun`.
- `gatehouse_openspec`: `Gatehouse.OpenSpec.Sessions` and `mix
  gatehouse.sessions` (new), `Gatehouse.OpenSpec.PersonQueue`.
- Writers that are not on `main` yet gain their envelope call in a task
  of their own once they land: `Gatehouse.Friction`
  (`count-every-refusal-an-agent-meets`), `Gatehouse.Verdicts`
  (`hand-back-a-lane-after-a-trial-merge`), `mix gatehouse.review`
  (`review-each-diff`), the lane start and report commands, the landing
  queue.
- `lagrange_loop`: `Lagrange.Loop.Runner.record/5` also appends an
  envelope row for `turn`, `repair`, `verdict` and `outcome` events.
- `.gatehouse.exs`: a `prices:` table and an `events:` retention key.
