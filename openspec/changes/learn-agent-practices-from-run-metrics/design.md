## Context

The session ingest of `record-agent-work-in-one-event-shape` reads the
harness's transcripts for a session and its subagents and appends
`agent_usage` and `agent_reliability` events to
`<git-common-dir>/gatehouse/events.jsonl` (`coding-loop/FR-168`,
`FR-170`); it stores no prompt, command or path (`verification/FR-1128`).
A transcript line for a tool call holds the tool name and input and, in a
later line, the result with its timestamp. `learn-from-each-incident`
keeps a local journal of failure signatures in the user cache directory,
promotes a signature to the committed `openspec/lessons.tsv` at three
rows or thirty minutes, and prints at most two draft proposals a week
(`verification/FR-1013` to `FR-1015`); a lesson ends in a check that is
not a Markdown file (`verification/FR-1016`).
`give-each-loop-role-a-versioned-skill` gives each loop role a skill
that every loop session follows (`coding-loop/FR-144`).

## Decisions

### D1. Six signals, each a count read from the transcript

| Signal | One count is |
|---|---|
| `whole_read` | a `Read` call with no `offset` and no `limit` whose result has more than `whole_read_lines` lines |
| `reread` | a `Read` of a path already read earlier in the same transcript, with no `Edit`, `Write` or `MultiEdit` of that path between the two |
| `big_result` | a tool result of more than `result_bytes` bytes |
| `long_report` | 1 when a subagent's last assistant text is over `report_bytes` bytes, else 0 |
| `poll` | a run of at least `poll_run` consecutive `Bash` calls with the same command |
| `slow_foreground` | a `Bash` call without `run_in_background` whose result came more than `slow_seconds` after the call, or reports a timeout |

Initial floors in `.gatehouse.exs` `waste: [whole_read_lines: 400,
result_bytes: 200_000, report_bytes: 4_000, poll_run: 4, slow_seconds:
120]`. They come from the owner's description of one run, not from a
measurement, and the first four weeks of events are the baseline from
which a person moves them. A transcript crossing a compaction boundary is
one transcript: a read after the boundary of a path read before it counts
as a `reread`, which is the case the owner saw. A path or command is
compared by a hash kept in memory during one ingest and never written.
Alternative: count tokens wasted (rejected: the transcript's token counts
are per turn, not per call, so a per-call token figure would be an
estimate dressed as a measurement).

### D2. One event per agent, counts only

`agent_waste` holds the agent id, the session id, the class and model
that `agent_usage` holds for the same agent, and the nonzero counts by
signal. It is written only when some count is nonzero, so the file grows
with waste and not with activity. The ingest is idempotent, as for
`agent_usage`. Alternative: put the counts on `agent_usage` (rejected:
that event is the weekly report's cost row; mixing a different cadence of
fields into it forces every reader to learn the new fields).

### D3. The hook warns once per target per session and never blocks

`waste-warn.sh` runs `PreToolUse` on `Read|Bash`. For a `Read` it checks
the file's line count against `whole_read_lines` when the call has no
`offset` and no `limit`, and the per-session table for the path's hash
with the file's size and modification time unchanged since that read. For
a `Bash` it checks the command's hash against the last commands in the
table and the command against the prefixes in `waste: [slow_commands:]`
(initial `mix precommit`, `mix prepush`, `mix test`) when the call has no
`run_in_background`. It prints one JSON object whose additional context
is one line, `waste: whole_read - lib/x.ex has 912 lines; read a part
with offset and limit or grep for the line`, and exits 0. It never prints
a `deny`. The table is kept under `<git-common-dir>/gatehouse/waste-seen/`
keyed by the hook input's agent id when present and its session id
otherwise, holding hashes, sizes and times only. A warning is given once
per signal and target per key. Every `waste_warned` event holds the
signal and the key. Any error of the hook exits 0 with no output. The
owner can silence the hook with `waste: [warn: false]`.

Why a warning: waste is a cost, not a harm, and a wrong read is a
judgment call (an agent may need the whole file); a refusal would cost a
retry for a call that may be right, and a line costs nothing when the call
is right. `route-each-task-to-the-cheapest-model-that-passes` warns for the
same reason. Whether warnings change behavior is measured (D5), not
assumed.

### D4. The practice file is data with a measure, the block is generated

`packages/gatehouse_openspec/priv/claude_plugin/practices.tsv`: the first
line `# version: N`, then rows `id`, `signal`, `since`, `text`, tab
separated. `signal` is one of the six names and is required, so a
practice nothing measures cannot be written; `since` is the date the
practice entered the file; `text` is at most 140 characters; the file
holds at most 12 rows. The initial rows:

| id | signal | text |
|---|---|---|
| `read-part` | `whole_read` | Read a long file in parts with offset and limit, or grep for the line you need. |
| `read-once` | `reread` | Do not read a file again unless it changed; note what you need the first time. |
| `small-output` | `big_result` | Pipe a command through head, tail or grep so its result stays small. |
| `short-report` | `long_report` | Hand back under 4000 bytes: sha, requirement ids, check result, open points. |
| `no-poll` | `poll` | Do not repeat a command to wait; run it in the background and wait for the notice. |
| `gate-background` | `slow_foreground` | Run precommit and long tests in the background. |

`mix gatehouse.practices` prints `practices (version N)` and the rows'
texts, one per line. `--sync` writes that block into
`skills/lagrange-lane-protocol/references/practices.md` between markers
and `--check` fails when that copy is out of date or when the file's
content differs from the base ref's with the same version, which makes a
change to the file carry its version bump. `SKILL.md` of the lane
protocol tells the agent to read `references/practices.md` before its
first task, which reaches every loop session (`coding-loop/FR-144`);
`references/lanes.md` of the orchestrator skill tells the orchestrator to
paste the output of `mix gatehouse.practices` into each dispatch brief,
which reaches subagents the loop does not start. The file is a protected
path of the contract guard: an agent's edit is refused, a person's or an
approved maintenance draft's applied by a person is not. Alternative:
only the generated copy, no file (rejected: the copy is a Markdown file
the lesson rule of `verification/FR-1016` would not accept as a check;
the TSV with its measured signal is what can be checked and measured).

### D5. A practice's effect is a before-and-after rate

`mix gatehouse.practices.effect` takes, per row, the share of agents with
the signal in the 14 days before `since` and the 14 days from it, over
the events. With at least `waste: [min_agents: 10]` agents on each side
it prints both shares and `effective` when the later share is at most 80%
of the earlier, `ineffective` otherwise; with fewer it prints
`n of min_agents`. The figure is before-and-after, not controlled, and
the output says so in its header; a floor moved in between breaks the
comparison, which is why the output names the floors in force. Alternative:
a control group of agents without the practice (rejected: it would
withhold a rule from agents to measure it).

### D6. Waste joins the lessons pipeline by share

The ingest appends to the journal, for each nonzero signal of an agent, a
row with source `waste`, signature `waste:<signal>[:<class>]` and cost 0,
only when `openspec/lessons.tsv` exists. The three-rows rule of
`verification/FR-1015` would promote a signal after three agents, which
is noise for a habit this common, so a `waste` signature is promoted when
it covers at least `waste: [promote_share: 0.20]` of the window's agents
(window 28 days) and at least `waste: [min_agents: 10]` agents. `mix lagrange.lessons` skips `waste` rows.
`mix gatehouse.practices.propose` (in `gatehouse_openspec`, beside the
events and the effect verdict it needs, so `lagrange_gen` takes no new
dependency) appends the promoted signature's rows to
`openspec/lessons.tsv` as `open`, and with `--write` writes a maintenance
draft `practice-SIGNAL-YYYYMMDD` (`schema: lagrange-minimal`,
`skip_specs: true`, `origin: agent`, `blast_radius: contained`) with a
`proposal.md` whose Why holds a metric evidence block, a `tasks.md` with
an attended task for a person to edit `practices.tsv` or a floor, and no
specs. The weekly cap is the `LAGRANGE_LESSONS_DRAFTS` setting, counted
over `practice-` drafts created in the week. The evidence block holds:
the share and the agent count in the window, the sums of the signal, the
shares of the last four weeks, the practice version in force and its
row's `since`, the verdict of `effect` for that row, and the
warned-versus-still-wasting counts. When the verdict is `ineffective`,
the draft's task is to replace the prose with a check (a hook that
blocks, a lint, a gate step), not to reword the practice; this is the
rule of `verification/FR-1016` applied to a practice. A draft does not approve itself; a person approves it, or a
standing rule they recorded does. The skill also states that a person's
correction to an agent is recorded with `mix lagrange.lessons add
--source agent-correction` and not only in a memory file, because a
memory file reaches one person's sessions and a ledger row reaches the
platform.

## Starting values

These are starting guesses from the owner's description of one run, not
measurements. Each is to be replaced by the first measured week (rows in
`docs/agents/measurements.md` marked `MEASURED <date>`), and none is a
claim about cost.

| Value | Starting guess | Where it is set |
|---|---|---|
| `whole_read_lines` | 400 | `.gatehouse.exs` `waste:` |
| `result_bytes` | 200000 | `.gatehouse.exs` `waste:` |
| `report_bytes` | 4000 | `.gatehouse.exs` `waste:` |
| `poll_run` | 4 | `.gatehouse.exs` `waste:` |
| `slow_seconds` | 120 | `.gatehouse.exs` `waste:` |
| `slow_commands` | `mix precommit`, `mix prepush`, `mix test` | `.gatehouse.exs` `waste:` |
| `promote_share` | 0.20 of the window's agents | `.gatehouse.exs` `waste:` |
| `min_agents` | 10 | `.gatehouse.exs` `waste:` |
| Windows | 28 days for promotion, 14 days either side for the effect | this spec |
| Effect rule | later share at most 80% of the earlier | this spec |
| Practice limits | 12 rows, 140 characters | this spec |
| The six initial practices | the table in D4 | `practices.tsv` |

## Risks / Trade-offs

- **A floor flags work that needed the whole file.** The signal is a
  rate to read in aggregate, not a verdict on one call; the hook's line
  says "read a part", not "do not".
- **A before-and-after rate credits a practice for a change that came
  from elsewhere** (a new model, a new task mix). The output says it is
  uncontrolled and names the floors; the lesson draft asks a person.
- **The practice file grows prose.** Twelve rows of 140 characters, each
  with a signal, bound it; a thirteenth is refused.
- **Agents read the block and ignore it.** The effect command shows it,
  and the response is a check, not more text.

## Enforcement

`coding-loop/FR-204` and `FR-205` are tested in
`packages/gatehouse_openspec/test/gatehouse/open_spec/waste_test.exs` and
`practices_test.exs` over fixture transcripts and events;
`verification/FR-1143` in `test/claude_plugin_waste_test.exs` through
the plugin harness; `verification/FR-1144` in
`packages/gatehouse_openspec/test/gatehouse/open_spec/practices_propose_test.exs`
over a fixture journal and events, in
`packages/lagrange_gen/test/mix/tasks/lagrange.lessons_waste_test.exs` for the
skip rule, and in the plugin test `test/claude_plugin_practices_test.exs` for the
skill text.

## Open Questions

None blocking. Noted for the person:

- The six floors, the promotion share, the 14-day windows and the six
  initial practices are starting values from one run's description.
- `mix gatehouse.brief --change` is not given the block, because it lives
  in `packages/gatehouse` and the file in the plugin. If a lane started
  outside the loop and without the plugin matters, the file can move to
  `packages/gatehouse/priv` and the brief can print it; the effect
  command would stay where it is.
- Whether a warning is enough is the effect command's question; if a
  signal stays high after two versions, the draft proposes a check.
