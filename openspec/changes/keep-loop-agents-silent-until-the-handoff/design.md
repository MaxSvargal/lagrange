## Context

The loop starts a headless agent CLI per session
(`Lagrange.Loop.Agent.CLI`: `claude -p --output-format stream-json
--verbose --setting-sources project --permission-mode bypassPermissions
--append-system-prompt --settings --json-schema --model --effort
--max-turns --max-budget-usd --tools`, with `GATEHOUSE_ACTOR=agent` and
`GATEHOUSE_LOOP=1` in its environment). `Lagrange.Loop.Prompt` holds a
constant system prompt, a closing-note schema (done, fragile, next,
partial, not_done, learned, stable_files, rest_tokens) and a
`PostToolUse` hook that prints the soft-limit message.
`Lagrange.Loop.RolePrompt` fixes the order of a role's prompt fields
(`coding-loop/FR-143`). `Lagrange.Loop.Handoff.build` makes a handoff
from files and git. The ledger weighs tokens as input 1.0, cache creation
1.25, cache read 0.1, output 5.0 (`coding-loop/FR-060`).

The owner saw on 2026-11-07 that agents narrate between tool calls and
write long reports. Four costs follow, none measured yet (the proposal's
Metric section lists the counts to take): output tokens priced at five
times input, narration re-sent as context on every later turn, wall time
at generation speed, and a session closer to its soft limit and to
compaction. Every fact a report holds is already known to the tooling
except the agent's open items and decisions.

The overlap with approved and drafted changes is in the proposal; this
design records only decisions about the remainder.

## Decisions

### D1. One rule, three homes, byte-equal, checked by name and text

The rule is a request, as all prompts are. Three homes carry it
(`Lagrange.Loop.Prompt`, the `lane-worker` definition, the lane protocol
skill) because the loop's roles, a lane's worker and an orchestrator's
lane skill each read a different one. A check in `ops` compares the
text, so a drift fails `precommit`. Alternative: a hook that denies a
tool call after long text (rejected: a hook runs on a tool call and
cannot see text before the model has written it; the control is the
count in D2).

### D2. Narration is counted from the transcript, as a count

The session ingest already reads every transcript. It adds
`narration_bytes` and `narration_blocks` to the session row: text blocks
that are not the final answer, thinking excluded. Only the two counts are
stored (`verification/FR-1128` forbids stored text). The signal
`narration` is the seventh of `learn-agent-practices-from-run-metrics`
and rides its floors in `.gatehouse.exs waste:`. A floor of 2000 bytes a
session is a first guess (see the table).

### D3. The handoff record is the closing note made a schema, filled by the tooling

`lagrange.handoff/1` has two kinds of field. Computed: `status`, `head`,
`base`, `shas`, `tasks`, `gates`, `failures`, `truncated`, `compactions`,
read from git, the verdict record, the failure report and run events.
Written: `open` and `decisions`, plus `stable_files` and `rest_tokens`
for a `partial` end (`coding-loop/FR-053`). The agent's final answer
schema shrinks to the written fields, so the agent cannot contradict git
and spends no output on what git says. Over-long strings are cut and
counted, and a missing answer yields a record from state: both follow the
rule that a tolerable defect never costs a model turn.

Failure classes are the classes the verdict and failure report carry
(`code`, `environment`, `flaky`); the record copies them and defines no
set of its own.

Storage is a run event (`handoff_record`) in the run database. The
lane report of `coding-loop/FR-153` is widened with the record's fields
and stays one file. `Lagrange.Loop.Handoff.Render` renders text and is
called in three places only; a source test pins that. Alternative: a
markdown report the agent writes and a parser reads (rejected: that is
the situation today).

### D4. The stable part is a file, rendered once per run

Putting the stable part first is not enough if its bytes change between
sessions: a timestamp, the budget left or a rules file edited mid-run
changes the cache key. So the runner renders the stable part once to
`<run dir>/prefix/<sha256>.md` and every session of the run reads it.
The variable part carries the task, the handoff and the budget left
(`coding-loop/FR-052`'s statement moves there). A second session whose
hash differs is `prefix_drift`. The cache share of the first call is the
measure of success; a first call with a low share on a warm run is the
signal that something changed the prefix.

This amends `coding-loop/FR-143`, which fixes the prompt fields in an
order that interleaves variable fields with stable ones. The amendment
belongs to `run-the-loop-the-same-on-every-host`, which owns that
requirement; its text and tasks are not on this tree. The tasks of
`coding-loop/FR-223` are marked blocked on it, and the first of them
reads the order that landed before it moves a field.

### D5. A missing environment is the host's, with a hint where the agent runs commands

`testing/FR-1059` already ends a gate step `environment` and exit 75 for
disk and Docker, and the loop already waits on it without a repair.
`converge-a-loop-host-in-one-command` adds `tools:` to a step. This
change adds `services:`, the same outcome for a service, and a hook for
the agent's own Bash commands, where the gate never runs. The hook adds
one line and nothing else; it cannot stop a session, so the line tells
the agent to end with status `environment`, and the record carries the
rest. The loop sends the wait to the orchestrator's feed with the fix.

### D6. The budget is a stop in the stream, in weighted tokens

The runner reads per-call usage already (`coding-loop/FR-052/S4`). It
adds the weighted tokens of each call to the task and stops at the call
that passes the budget. Kind `spend` joins `soft`, `hard` and
`compacted` of `coding-loop/FR-053`; a task stopped for spend keeps its
diff under a ref, writes a record of status `over_budget` and parks with
the reason `budget`, so a person or the orchestrator can `continue` it
with a higher budget. With no setting the budget comes from the class's
own history, three times the median after `min_sample` tasks, so a new
product has none until it has data. Comparison is `metrics --compare
DATE` over the same classes in the two windows; a class in one window
only is omitted, since it says nothing about change.

### D7. Quiet tool output is a digest with a balance, and the balance is a measurement

The digest cuts output an agent reads; it must not cut what repairs a
failure. So a failure keeps its assertion diff, the application's frames,
the seed and file and line, and the cut falls on passing steps, repeated
warnings and framework frames. The risk is a digest too terse, where the
agent opens the full log or loops on repairs. The session ingest counts
reads of a digest's log path as `full_log_opens`, and the repair loop's
rounds per failure are already events; the weekly report puts both beside
the digest and names `digest too terse` when either rises. The digest
therefore corrects itself through a person's reading of one report, with
no automatic widening.

The surfaces are four: the gate runner (`testing/FR-1062` already limits
what a gate run prints), the Gatehouse tasks, the git hook scripts (the
pre-push `scr status` lines), and `mix test` through a formatter that
`Gatehouse.Digest.Formatter` provides when the actor is `agent`. One
function, `Gatehouse.Digest`, does the grouping and trimming; the
surfaces call it. Where an RTK-style proxy runs in front of a command,
the digest and the proxy do not conflict, since the digest decides what
the command prints and a proxy only shortens what it prints; the repo
ships no proxy and this change does not.

### D8. The loop hands off early on cost and quality; compaction stays as a counted safety valve

`coding-loop/FR-033` and `FR-053` already forbid sending a compaction and
stop a session at 0.8 of `session_tokens`. This change keeps the CLI's
automatic compaction on, because a loop that turned it off would meet
the window as a hard failure, and because the valve costs nothing while
it never fires. The threshold at which the loop itself hands off is a
different decision: it trades the cost of a longer context (every turn
re-reads it, at cache-read price) against the quality of a model that
works in a large context and the cost of a new session (a prefix read
and a handoff). So `stop_share` (0.6) is not derived from where the CLI
compacts; the CLI's point is moved, where the installed version offers a
way, to at least `stop_share + compact_margin` (0.85 of the window), so
the valve is far above the stop. The name of the CLI setting or variable
is not assumed anywhere in this draft: task 7.1 reads the installed
version's documentation and records a run, and the requirement binds the
recorded name. The valve firing is an incident: an event, kind
`compacted` of `coding-loop/FR-053`, and a count in the record and in
`metrics`. `metrics` shows tokens per closed task and reviewer rejections
by band of the session's peak, so `stop_share` is moved on those figures
and not by feeling.

Repairs (`coding-loop/FR-004`) resume the same session (`resume` with
mode `:same` in the runner), so each round adds its findings and the
coder's answer to a context that already holds the task. A repair
resumes while the task has had fewer than `repair_resume_rounds` rounds
and the session is below `stop_share`; after that it starts a fresh
session on the same model from the record, the findings and the last
`open`. This counts as a repair round and is not the single restart of
`FR-004`, which still changes the model. It amends the sentence of
`FR-004` that says a repair resumes the coder's session; the amendment is
named here and in the tasks, and is for the owner of `FR-004` to accept
when this draft is approved.

For the orchestrator, a client that compacts at a size gets `due:
context` below it, and the hand-off is at a batch boundary from the
handoff file; the trigger `due: compaction` of `coding-loop/FR-198` fires
after the compaction and is amended by an SCR in that change. Clearing
stale tool results and sending bulky reads to subagents are rules in the
skill text, checked by a plugin test on the text; no code clears
results.

### D9. A subagent is a declared, bounded, counted thing

`Lagrange.Loop.Agent.CLI` runs `claude -p --permission-mode
bypassPermissions` with the default tool set unless a role sets
`tools:`, so any loop agent can spawn subagents without limit. The
spend of those subagents is real, and a fan-out inside an agent
duplicates what lanes already do under the loop's budget and review.
`roles: [ROLE: [subagents: [allow:, model:, max:]]]` makes the choice
explicit per role. The tool list is the first control (a role that may
not spawn has no spawn tool), a `PreToolUse` hook the second (the count,
one at a time, no nesting, the declared model): a hook can see a tool's
input before it runs, unlike prose. The loop's existing `--json-schema`,
`--max-turns` and `--max-budget-usd` are kept as they are; the spend
rule of `coding-loop/FR-225` is the counted one, and `--max-budget-usd`
stays as a backstop that a task's own budget should reach first. The
name of the spawning tool, how a subagent's model is set (an argument,
an agent definition or a variable) and whether `--max-budget-usd`
includes subagent cost are harness facts recorded by task 8.1 from the
installed version, not assumed. Read-only exploration is the intended
use; shipping the lowest model tier for it is the point, and a role
that needs more declares so and is measured by the spawn and token
columns.

## Starting values (all guesses until measured)

| Value | Starting | Why a guess |
|---|---|---|
| `waste: [narration_bytes:]` | 2000 per session | No transcript has been counted yet |
| `digest: [top:]` | 3 | The 20-line `scr status` case shows one kind |
| `digest: [bytes:]` | 4096 for passing steps | Quiet gate runs print under 2 KB (`testing/FR-1062`) |
| `digest: [rise:]` | 0.25 | A rise worth a person's look, not a measured noise level |
| `loop: [task_budget_factor:]` | 3.0 | Same as the route draft's cost margin |
| `loop: [stop_share:]` | 0.6 | The owner's example figure; to be moved on the band figures of `coding-loop/FR-226` |
| `loop: [compact_margin:]` | 0.25 | A wide margin so the valve never fires first |
| `loop: [repair_resume_rounds:]` | 1 | One resume is cheap; a second grows a context that already holds the task |
| `roles: [ROLE: [subagents: [max:]]]` | 3, with `allow: false` by default | No spawn has been counted yet |
| line cut for a record string | 200 characters | A sentence, not a paragraph |

Every row is replaced by a measured figure with `MEASURED <date>` and a
line in `docs/agents/measurements.md` when the first 14 days exist.

## Reuse record

- Reused: `Lagrange.Loop.Agent.CLI`, `Prompt`, `RolePrompt` and `Handoff`
  of `coding-loop/FR-033` and `FR-143`; the usage reading of
  `coding-loop/FR-052`; the overflow kinds and the kept-diff ref of
  `coding-loop/FR-053`; `Gatehouse.LaneReport` of
  `coding-loop/FR-153`; the session ingest and practice file of
  `coding-loop/FR-168` and `FR-204`; the `environment` outcome and exit 75
  of `testing/FR-1059`; the quiet gate run of `testing/FR-1062`;
  `Gatehouse.Actor`; `Gatehouse.OpenSpec.PersonQueue`; `status` and
  `metrics` of `coding-loop/FR-174`; the weekly report of
  `report-cost-speed-and-quality-each-week`.
- New: `Lagrange.Loop.Handoff.Record` and `Handoff.Render`,
  `Gatehouse.Digest` with its ExUnit formatter, the `services:` step key,
  `environment-hint.sh`, the stable-prefix file, the task budget, `metrics
  --compare`, `stop_share`.
- Rejected: a model-written summary (`coding-loop/FR-033` forbids it); a
  denial hook for prose (cannot see text first); capping thinking (the
  effort is the class's, `coding-loop/FR-165`); a digest that never shows
  a failure's trace (the repair would reopen the log); shipping a command
  proxy (the repo carries none).

## Enforcement

- `coding-loop/FR-221`: tests in `lagrange_loop` over the built prompts
  and CLI arguments; in `gatehouse_openspec` over recorded transcripts
  for the ingest and the signal; an `ops` test for the three homes.
- `coding-loop/FR-222`: tests in `lagrange_loop` over a fixture repository
  and a fixture failure report; a source test that pins the callers of
  `Handoff.Render`.
- `coding-loop/FR-223`: tests in `lagrange_loop` over built prompts, a
  mid-run edit and a recorded stream.
- `coding-loop/FR-224`: tests in `gatehouse` for `services:` over shim
  probes; a plugin test in `gatehouse_openspec` for the hook; a runner
  test for the wait and the resume.
- `coding-loop/FR-225`, `FR-226`, `FR-227`: tests in `lagrange_loop` over recorded
  streams and fixture events.
- `testing/FR-1108`: tests in `gatehouse` over fixture hook, gate and
  ExUnit output, and a report test over fixture weeks.
- Each task's Fault-injection and Caught-by lines are in `tasks.md`.

## Risks / Trade-offs

- [A digest too terse] an agent reopens logs or repairs wrongly. The
  balance of D7 measures both, and `--verbose` is one flag away.
- [A rule that is ignored] the quiet rule is a request. The `narration`
  signal and the before-and-after view show whether it works; if not,
  the next step is a different prompt, not a hook.
- [Silence that hides a stall] with no narration the log shows fewer
  words. Status, events and the stall detection of
  `record-agent-work-in-one-event-shape` stay the way a stall is seen.
- [A tight budget] a task ends `over_budget` that would have finished.
  The budget starts at three times the median, a person can `continue`
  with a higher figure, and `over_budget` tasks that later close are in
  the metric.
- [A cache prefix that moves] a harness change to the system prompt
  moves the cache. The first-call share shows it; nothing here can stop it.
- [Early stop costs a session] stopping at 0.6 starts a new session more
  often and re-reads the prefix. Re-reading is a cache read at 0.1; the
  compaction it replaces is a summary of unknown quality.

## Migration Plan

The quiet rule and the counts first (no behavior beyond a prompt), then
the digest (a person's runs are untouched), then the record and the
stable prefix, then the budget, the early stop and the SCR. The
environment hook goes last since it depends on `tools:` from
`converge-a-loop-host-in-one-command`. The comparison starts at the date
of the first merge of FR-221's tasks.

## Open Questions

1. What is the exact Claude Code setting or environment variable that
   moves the point at which the CLI auto-compacts, in a headless
   session, for the installed version? Not guessed here. Task 7.1 reads
   the installed version's own documentation and records a run, and
   writes the name, the version and the unit (a share or a token count)
   into this design. If the version offers none, `coding-loop/FR-226`
   S3 is satisfied by the absence of the setting, and the valve stays at
   the CLI's default, which is still above `stop_share`.
2. Does an output style or a setting in `--settings` shorten the agent's
   narration better than a prompt rule? Not assumed; a task after the
   first measured fortnight may compare them on the same classes.
3. Whether the harness can clear old tool results in place for a
   headless session. The skill text says to do so where the client can;
   no requirement depends on it.
4. What is the subagent-spawning tool's name in the installed CLI, how is
   a subagent's model set, and does `--max-budget-usd` include a
   subagent's cost? Task 8.1 records a run and writes the answers here;
   `coding-loop/FR-227` binds the recorded names.
