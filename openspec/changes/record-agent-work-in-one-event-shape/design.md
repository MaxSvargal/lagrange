## Context

MEASURED 2026-11-06, the shared directory
`<git-common-dir>/gatehouse/` of the Lagrange checkout:

| Source | Rows | Shape | Missing |
|---|---|---|---|
| `ledger.tsv` (`verification/FR-078`) | 64,018, 29.0 MB, 2026-10-28 to 2026-11-05 | time, gate, step, status, seconds, short sha, message on 4,720 rows | lane, change, task, actor, model |
| `friction.tsv` (`verification/FR-1106`, lane only) | 2, both a smoke test | time, source, key, branch, head, fix | change, task, actor |
| `verdicts.jsonl` (`testing/FR-1033`, lane only) | 3, all `handback` `failed` | at, commit, tree, gate, status, failed[step, finding] | lane, actor; findings are raw text |
| `ids.tsv` (`verification/FR-1105`, lane only) | 42 | id, branch, worktree, time | not an outcome |
| loop events, Postgres `lagrange_loop` | 0 (database absent) | loop, task run, change, task, kind, data with model, effort, tokens, cost | sha, actor |
| subagent transcripts, `$CLAUDE_CONFIG_DIR/projects/*/<session>/subagents/` | 1,726 files, 582 top-level sessions | per message usage, model, effort, branch, cwd, timestamp; `.meta.json` with type, parent tool use, finished | nothing reads them |
| `docs/agents/measurements.md`, `docs/measurements/2026.md` | 9 and 6 MEASURED entries | prose | machine-readable form |

Gate counts from the catch ledger, grouped by (time, gate, sha) into
runs: `precommit` 1,945 runs on 851 heads, 72% of heads passed their
first run; `prepush` 316 runs on 204 heads, 61%. Lead time from a
lane's first commit to its merge on `main`, 126 merges since
2026-10-30: median 37 min, p90 376 min. These are the baselines the
report of `report-cost-speed-and-quality-each-week` starts from; they
need lanes to be exact, which this change supplies.

## Decisions

### D1. One append-only JSON-lines file beside the ledgers

`Gatehouse.Events.append(root, kind, data, opts)` writes one line to
`<common>/gatehouse/events.jsonl`:

```
{"v":1,"id":"...","at":"2026-11-06T10:00:00Z","repo":"lagrange",
 "lane":"lane/metrics","change":"record-agent-work-in-one-event-shape",
 "task":"1.1","actor":"subagent","model":"sonnet","effort":"medium",
 "sha":"<40 hex>","kind":"gate_step","source":"precommit","ctx":"lane",
 "data":{"step":"format","status":"failed","seconds":1.4}}
```

`id` is a hash of the other keys, so a re-import or re-ingest can
recognise its own rows. `repo` is the `repo:` key of `.gatehouse.exs`
or the basename of the main checkout. `data` holds numbers, booleans
and keys only (D4). One write per line with `:append`, under 4 KiB, so
concurrent writers from several worktrees do not interleave.

Alternatives: new columns in `ledger.tsv` (rejected: `Gatehouse.Report`
parses five columns and `verification/FR-078` fixes them); a SQLite or
DETS file (rejected: concurrent writers from several VMs and the
shell hooks need a lock; a line append needs none); Postgres (rejected:
gatehouse runs without a database).

### D2. Context resolution

In order, first value wins per key, and `ctx` names the last source
used:

1. `GATEHOUSE_ACTOR`, `GATEHOUSE_LANE`, `GATEHOUSE_CHANGE`,
   `GATEHOUSE_TASK`, `GATEHOUSE_MODEL`, `GATEHOUSE_EFFORT` (the loop
   runner sets them for its gate runs).
2. The lane context file `gatehouse-lane.json` in the worktree's
   private git directory (`git rev-parse --git-dir`), written by `mix
   gatehouse.lane.start` (`start-and-hand-back-a-lane-by-command`)
   with change, task class, model, effort and actor. Until that lands
   the file is written by `mix gatehouse.events context --change C
   --task T --actor A --model M --effort E`, which the orchestrator's
   brief can call.
3. Git: branch and head sha.
4. Inference for `actor` only: `CLAUDECODE=1` means `orchestrator`,
   otherwise `person` (D8). `ctx` is then `inferred`.

The private git directory is per worktree, so two lanes never read
each other's context, and nothing is committed.

### D3. Writers

| Writer | Kind | `data` |
|---|---|---|
| `Gatehouse.Catches.record/3` | `gate_step` | gate, step, status, seconds |
| `Gatehouse.Gates` at gate end | `gate_run` | gate, status, seconds, steps failed |
| `Gatehouse.HeavyRun.hold/2` | `wait` | on `heavy_run`, ms, holder label key |
| `Gatehouse.OpenSpec.PersonQueue` run | `person_item` | item id, type, state `opened` or `closed` |
| `Lagrange.Loop.Runner.record/5` | `loop_turn`, `loop_repair`, `loop_verdict`, `loop_outcome` | tokens, cost, wall ms, outcome |
| `mix gatehouse.sessions ingest` | `agent_usage`, `agent_reliability`, `wait` | D5, D6 |
| `Gatehouse.Friction` (lane) | `refusal` | source, key |
| `Gatehouse.Verdicts` (lane) | `verdict` | gate, status, failed steps with signatures |
| `mix gatehouse.review` (lane) | `review_finding`, `review_disposition` | D7 |
| landing queue (lane) | `land` | state `enqueued`, `started`, `landed`, `returned` |
| lane start and report (lane) | `lane_started`, `lane_reported` | class, model, effort |

A writer calls `append` after its own write and ignores its result
except to print it. The person queue is derived, so it diffs its items
against the last `person_item` state per id: a new id is `opened`, a
gone id is `closed`. The age of an item is coarse by the interval
between runs; the report states that.

### D4. Hygiene

- **No text.** `Gatehouse.Events.append/4` rejects any string value in
  `data` over 80 bytes or holding a space, and the writers pass keys.
  A finding becomes `{step, signature}`, the signature being the first
  12 hex of SHA-256 over its first line with digits, hex runs and
  absolute paths replaced by placeholders, the normalisation of
  `learn-from-each-incident`'s journal.
- **Test rows.** Under `MIX_ENV=test`, or a root below
  `System.tmp_dir!/0`, the event carries `"test":true`. Readers skip
  them unless `--with-test`.
- **Exclusion.** `mix gatehouse.events exclude ID... --reason KEY`
  appends `{"kind":"exclude","data":{"ids":[...],"reason":KEY}}`. Rows
  are never edited; readers apply exclusions.
- **Retention.** `mix gatehouse.events compact` takes the file lock,
  folds rows older than `events: [retain_days: 180]` into one
  `aggregate` row per ISO week and (repo, lane, change, kind, actor,
  model) with count and sums of each numeric field, and rewrites the
  file through a temporary file and a rename. The weekly report runs it.

### D5. Session ingest

`mix gatehouse.sessions ingest [--dir DIR]`, default
`$CLAUDE_CONFIG_DIR/projects` or `~/.claude/projects`:

- Reads each top-level session file and each
  `subagents/agent-<id>.jsonl` whose `cwd` is inside a worktree of this
  checkout (same common git directory).
- Per agent: the distinct assistant message ids, with usage taken once
  per id (the file repeats it per content block); sums of input, cache
  write, cache read and output tokens; the model with the most output
  tokens; effort; tool uses; first and last timestamp; `finished` from
  `.meta.json`; the parent's agent or session id.
- Lane, change and task from the lane context file of the agent's
  `cwd`, else its `gitBranch`. Actor: `subagent` for a sidechain,
  `orchestrator` for a top-level session in an agent harness.
- USD at the `prices:` table of `.gatehouse.exs`
  (`%{"<model id>" => %{input: _, cache_write: _, cache_read: _,
  output: _}}` in USD per million tokens, copied from the provider's
  list with a `prices_as_of:` date);
  a model without a row gives `usd: null`.
- Idempotent by `(agent id, message count)`: an agent already ingested
  with the same count adds nothing; a grown transcript adds a delta
  event for the new message ids only. Readers sum deltas.
- It keeps no text. The reader reads message text only to test the
  never-ask markers of D6 and the trailing question mark, and stores
  the booleans.

### D6. Reliability from the same pass

Per agent, in an `agent_reliability` event:

- `handback_failed`: a sidechain marked finished whose last assistant
  message has no text block, or whose lane has no `lane_reported`
  event when the lane file exists.
- `resumes` and `nudges`: `SendMessage` tool uses in the parent naming
  the agent, after its last line (resume) or before it (nudge).
- `questions`: `AskUserQuestion` uses, plus one when the final text
  ends with `?`; `never_ask: true` when the agent's brief holds a marker
  from `sessions: [never_ask: [...]]` in `.gatehouse.exs` (default
  `"Do not stop to ask"`, `"never ask"`).
- `stalls`: gaps of `stall_minutes` (15) or more between a tool result
  or user line and the next assistant line. A long tool call is not a
  stall.
- `answer_ms` for each `AskUserQuestion` in an orchestrator session:
  from the use to its result, emitted as a `wait` event `on: person`.

### D7. Review findings

`mix gatehouse.review` and the reviewer's verdict record each finding
as `review_finding` with `{finding, change, file, rule, anchor}`, where
`anchor` is a hash of the cited line's trimmed text and `finding` a
hash of the rest, never the message. At landing, a finding whose anchor
is no longer in the file, or whose next review run no longer reports
it, gets `review_disposition` `confirmed` (the rule-yield rule of
`review-each-diff`); one still present gets `dismissed`. `mix
gatehouse.review --mark FINDING confirmed|dismissed` overrides both.

### D8. The actor is declared first and inferred last, visibly

Decided (orchestrator, 2026-11-06). `GATEHOUSE_ACTOR` wins, then the
lane context file (`subagent` or `loop`); with neither, `CLAUDECODE=1`
means `orchestrator` and its absence `person`, with `ctx: inferred`.
Rationale: the harness sets `CLAUDECODE` in every shell it starts, so
the inference is right for the orchestrator in the main checkout and
for a person in their own terminal. Its one blind spot, a subagent
working without a lane file, is counted as the orchestrator; the
report's inferred share makes that visible instead of hiding it in
`unknown`.

### D9. Transcripts are the source; a hook is only a trigger

Decided (orchestrator, 2026-11-06). Rationale: the harness writes a
transcript for every session and subagent already, a reader is
idempotent (D5) and catches up after a crash or a missed run, and a
`SubagentStop` hook sees only what the harness passes it. A hook that
calls `mix gatehouse.sessions ingest` may be added to run it sooner; it
adds no data.

### D10. Prices from the repository, dated, never guessed

Decided (orchestrator, 2026-11-06). `.gatehouse.exs` holds `prices:`
(USD per million tokens per model and kind) and `prices_as_of:`; each
`agent_usage` event carries the `prices_as_of` it was priced with, and
a model with no row gets `usd: null`. Rationale: `gatehouse` must not
depend on `lagrange_model_access`, whose estimates serve billing; a
dated table shows which prices a figure used; a guessed price would
make the north-star wrong without saying so, while a null is counted
and shown as a lower bound (`verification/FR-1132`).

### D11. List price, with tokens beside it

Decided (orchestrator, 2026-11-06). Rationale: what a plan seat costs
per token is not knowable per call, and the plan's weekly allowance is
the loop's business (`coding-loop/FR-060`). List price is comparable
across weeks and models; tokens show the volume when prices move.

### D12. Retention of 180 days, ingest at least weekly

Decided (orchestrator, 2026-11-06). Raw events older than 180 days fold
into weekly aggregates (D4), which are kept. Rationale: four weekly
reports and a quarter's trends need raw rows; older trends need only
sums. The harness deletes transcripts after its cleanup period, so the
weekly report runs the ingest first and a missed week is caught up by
the next run while the files still exist.

## Reuse record

## Enforcement

The scenarios of `verification/FR-1127` to `FR-1129` and
`coding-loop/FR-168` to `FR-171` in the `gatehouse` and
`gatehouse_openspec` suites, over fixture repositories, fixture
transcripts and fixture ledgers the tests write. The no-text rule is
a property over generated findings (`verification/FR-1128/S2`).

## Risks / Trade-offs

- **Two copies of the dedupe rule.** A fixture shared by both packages'
  tests keeps them equal.
- **Inferred actors.** Visible in the report's data-quality line.
- **File growth.** About 7,000 gate-step rows a day at today's rate,
  near 1 MB; compaction bounds it.

## Implementation decisions

Recorded by the implementing lane on 2026-11-06, best practice where the
artifacts left a choice:

- **`ctx` value.** `env` when any `GATEHOUSE_*` variable supplied a
  value, else `lane` when the lane file did, else `inferred` when the
  actor was inferred. S1 and S2 fix this reading of "the last source
  used": git always supplies the branch and sha, so it never names `ctx`.
- **`lane` is the branch** when nothing declares it, `main` included; a
  detached head gives null.
- **`gate_run` is written by `Gatehouse.Catches.record/4`**, which
  `run_gate/3` calls once at its end with the run's wall time
  (`seconds:`). `mix openspec.check` gets the event the same way, and the
  test drives the writer without a configured project.
- **Injected environment.** `Gatehouse.Events.append/4` and
  `Catches.record/4` take `env:`, the map the context is read from, so a
  test never writes the OS environment (`testing/FR-039`).
- **Step names are keys.** A writer passes `Gatehouse.Events.key/1`,
  whitespace runs as `_`; `packages compile alone` becomes
  `packages_compile_alone`.

- **Compaction drops what readers skip.** Test and excluded events past
  the retention are dropped, not folded; aggregate and exclusion rows are
  kept. An aggregate of the same ISO week and group is merged in place,
  so a later run that folds more rows of that week adds no second row. A
  string field is counted per value (`values.status.failed`), a number
  summed, `true` counted.
- **Compaction and appends.** Appends take no lock. Compaction writes a
  temporary file, then copies any bytes appended since it read the file,
  then renames; an append in the last instant before the rename can be
  lost, which a weekly run accepts.
- **Imported rows** carry actor `unknown`, `ctx` `imported` and the row's
  time, sha and branch; their id hashes the source file, the row and its
  occurrence among equal rows, so a compacted source re-imports nothing.
  A catch row's message and a verdict's finding become a signature.
  A ledger row matching a live `gate_step` by minute, gate, step and sha
  is skipped: a gate with events writes both, and the import is for the
  history before them. The first import ran before this rule and
  excluded the 216 such rows with reason `live_duplicate`.
- **"Under `MIX_ENV=test`" means a test run.** `mix precommit` and
  `mix prepush` prefer the `:test` environment, and a gate reruns itself
  with `MIX_ENV` set to it, so `Mix.env()` and the OS variable say
  nothing about a test run. An event is marked `test` when ExUnit is
  running in the writing VM (`Gatehouse.Events.test_run?/0`) or the root
  is below `System.tmp_dir!/0`. The 168 gate events this lane's own
  precommit runs wrote before the fix carry `"test":true` and stay
  skipped; they are not rewritten, rows are never edited.
- **Session ingest.** An agent's id is its transcript name (the session
  id, or the subagent id after `agent-`); its parent is
  `.meta.json`'s `parentAgentId`, else the session id. The first line
  with a `cwd` decides the checkout: an existing directory must share
  this checkout's common git directory; a removed one must sit beside a
  linked worktree of it, outside the system temporary directory. Lane is
  the transcript's `gitBranch`; change and task come from the lane file
  of an existing `cwd`. A delta event's `seen` is the agent's message
  count after it, and its id hashes the agent and `seen`, so two runs
  that race write the same id. Usage per message is its last line's, as
  in `Lagrange.Loop.Agent.Stream.calls/1`; the two share the fixture
  `packages/gatehouse_openspec/test/fixtures/sessions/subagent.jsonl`,
  and `packages/lagrange_loop/test/lagrange/loop/agent/stream_test.exs`
  is new with this change (no stream test existed). A price row must
  name all four kinds, else USD is null. A cache write is priced at the
  row's `cache_write`, the 5-minute rate: MEASURED 2026-11-06, the
  transcripts of this lane hold 5-minute writes only.
- **Reliability per message count.** `agent_reliability` is keyed by
  agent and message count like the usage deltas, so an agent that grows
  after an ingest (a resume) gets a newer event with whole-agent figures;
  readers take each agent's event with the largest `seen`. A `wait` on
  the person is keyed by agent and tool use. Neither is written twice.
- **Hand-back.** Judged for a finished subagent: no text block in its
  last message, or a lane file at its `cwd` and no `lane_reported` event
  for its `gitBranch`. A running subagent gets null. A top-level session
  is judged by the lane condition only, since it reports to the person.
- **Resume or nudge.** The `SendMessage` uses naming an agent (`to`, else
  `recipient`) are read from the transcripts of its own session: the
  top-level file and its subagents, read whatever their `cwd`, keeping
  only the name and time. A message is a resume when the agent's last
  line at or before it was a final assistant line (text, no tool use) or
  the agent wrote nothing after it; otherwise a nudge. The harness's
  reply ("Resuming agent" or "queued") is not used: it is text and may
  change.
- **Stalls and questions.** A stall is measured from the last user line
  (a tool result or a message) to the next assistant line, so a tool's
  own run time is never one. `stall_minutes` and `never_ask` come from
  `sessions:` in `.gatehouse.exs`; markers match case-insensitively. A
  person `wait` is recorded for top-level sessions only, as the
  requirement says; a subagent's `AskUserQuestion` counts as a question.
- **Return value.** `ingest/2` returns counts per kind (`usage`,
  `reliability`, `waits`) and `agents`, in place of one `events` count.
  `CLAUDE_CONFIG_DIR` is read by the Mix task and passed as `env:`, since
  a library module may not read the OS environment (`platform/FR-070`).
- **Agents that work on a checkout from another directory are not
  attributed.** MEASURED 2026-11-06 over 582 session and 1,731 subagent
  transcripts: 143 Lagrange lane agents ran with `cwd` in the RESHER
  orchestrator's worktree and reached Lagrange by absolute paths, so the
  ingest, which follows the requirement's working-directory rule, reads
  none of them. Starting lane agents in their worktree (the lane start
  command of task 5.4) closes it; until then the weekly cost is a lower
  bound.
- **Prices.** `.gatehouse.exs` is read-only for this lane; SCR-001 holds
  the table to add. Until it lands every `agent_usage` event has
  `usd: null`.

- **Heavy-run waits.** `Gatehouse.HeavyRun.hold/3` takes `root:`,
  `clock:` and `sleep:`; the wait is measured from the first attempt to
  the lock taken, so a free lock gives `ms: 0`. The event is written only
  when `root:` is given (the gate, the lane runner and
  `mix gatehouse.heavy` pass it); `turn/2` is a guarded single attempt
  and writes none. The holder is the label as a key. An append that fails
  prints to stderr and never fails the held run.
- **Heavy-run tests own a git repository.** `Gatehouse.Events.path/1`
  resolves through git, so a test directory inside the checkout wrote to
  the shared event file; each heavy-run test now runs `git init` in its
  temporary directory, and the fake lane writes under `tmp/`, which the
  clean-checkout check allows. The six events leaked before the fix are
  excluded with reason `test_leak`.

- **Person items.** `Gatehouse.OpenSpec.PersonQueue.record/3` folds the
  `person_item` events read under the run's own test mark to the open
  ids, so a leaked test event never opens or closes a real item. Only a
  run on the default window records: `--within` changes which debt rows
  count as a deadline, and a narrower run would close items the default
  run lists. `PersonQueue.run/2` holds that rule so a test drives it
  with a root rather than the application environment; the Mix task
  prints what it returns. An append that fails is printed and the queue
  still lists.

- **Loop envelope rows.** `Lagrange.Loop.Runner.record/5` appends
  `loop_turn` for `turn`, `loop_repair` for `repair`, `loop_verdict` for
  `verdict`, and `loop_outcome` for `closed` (`scope: task`, outcome
  `converged`, with the task's tokens, USD and wall time) and for
  `loop_ended` (`scope: loop`, outcome and exit). Token fields use the
  `agent_usage` names (`cache_write`, `usd`); text fields such as a
  verdict's reason or ask stay in Postgres. The test's "one turn and one
  repair" is read as a task whose first turn fails the check: its
  repair is a second turn, so it asserts two `loop_turn` and one
  `loop_repair`.
- **The loop's variables.** One function builds `GATEHOUSE_LANE`
  (the change's branch), `CHANGE`, `TASK`, `MODEL` and `EFFORT`; the
  runner passes them to every check as `env:` (the `:check` function
  takes a fourth argument, the options, and its callers moved) and
  appends its own rows with them as the environment plus
  `GATEHOUSE_ACTOR=loop`, so `ctx` is `env`.
- **`GATEHOUSE_ACTOR` keeps its diff-check meaning.** The loop's checks
  and coder set `GATEHOUSE_ACTOR=agent` so a diff check refuses them
  (`verification/FR-1003`); setting `loop` there would make the coder a
  person and let it edit read-only paths. `Gatehouse.Events.context/2`
  therefore maps `agent` to `loop` under `GATEHOUSE_LOOP=1` and to
  `subagent` otherwise, and `runner` to `loop`. A failed append prints
  and never stops the loop.

## Open Questions

None.
