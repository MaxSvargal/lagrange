## Context

`Runner.judge/8` asks `overflow/3` for a kind. `overflow/3` returns `"soft"`
for any note with `partial: true`, whatever the context. `overflowed/7` then
reads `rest_tokens` and returns `split` when the estimate is not an integer.
The stable-point message (`Prompt.soft_output/0`) is the only text that asks
for `rest_tokens`. The `on_call` callback of `turn/2` writes it to the hook
file when a call's context reaches `soft_share * session_tokens`.
`coding-loop/FR-053` and `coding-loop/FR-034` live in the approved, unarchived
`run-a-change-through-a-coding-loop`, so this change adds requirements that
narrow them and leaves their text alone. The measurements are in the
proposal.

## Decisions

### D1. "Soft" means the soft share was reached in this turn

`overflow/3` also takes the soft figure and reads `figures.peak`, the
largest call of the turn just ended. A partial note counts as `"soft"` only
when `figures.peak >= soft`. That is the threshold at which `on_call`
delivers the message, so the runner and the hook agree without reading the
hook file. A resumed session's earlier peak does not count: `attempt/4`
removes the hook file before each turn, so a turn below the soft share
never got the message. `hard` and `compacted` stay as they are.

Rejected: checking `File.exists?(st.soft)`. It gives the same answer, but it
puts a file-system read into a pure classification and fails when the hook
path is not writable.

### D2. A stop takes the blocked path

`judge/8` gains a clause before the overflow clause: a partial note with
`figures.peak < soft` goes to `stopped/6`. It calls `keep/3` for the ref,
records a `stopped` event (`task`, `peak`, `soft`, `note`) and calls
`park_kept/5` with `blocked: task ID: TEXT`. TEXT is the first line of
`blocked`, `not_done` or `next`, cut to 200 characters, which is the same
shape `coding-loop/FR-234` gives. The clause commits no stable part, and
since `tasks.md` progress lines are no stable part (`coding-loop/FR-234/S2`),
8.1 and 10.1 of the measured run would keep their diffs under the ref. The
`Overflows:` block of `Status` reads `overflow` events only, so stops stay
out of it with no change there; the ask shows under `Runs:`.

Rejected: sending the stop to the repair ladder. The check passed in all
seven runs, so a repair has no finding to give. Rejected: a new outcome name
in the `overflow` event. A stop is not an overflow, and keeping it out of
that event keeps `coding-loop/FR-053`'s per-kind counts true.

### D3. An unknown estimate is `choose`

In `overflowed/7` the `cond` becomes: `blocked`, then an integer rest that
fits (`continue`), then an integer rest that does not fit (`split`), then a
missing rest (`choose`, "no estimate of the rest"), then the existing
`choose` for a fitting rest with too many findings. The existing ask text
for `choose` stays.

### D4. The turn records its start, and its output from the result

`Stream.figures/1` adds `start_context`, the context of the first call of
`calls/1`, and takes `output` from `result(events)["usage"]["output_tokens"]`
when it is an integer, falling back to the per-call sum. `usage_peak.jsonl`
(CLI 2.1.280) shows the per-call `assistant` usage carries 51 output tokens
where the `result` event carries 316. `Runner.record_turn/6` writes
`"start_context"`. `Status.sessions/2` takes the first turn's
`start_context` and prints `start N` before `peak`. The ramp-up figure
becomes `ramp-up N re-read`, which still matches the `ramp-up N` regex of
`coding-loop/FR-034/S3`. `before_first_edit/1` keeps adding `context +
output` per call. Its output part now uses per-call figures that are known
to be low; its share is under 1% and is left alone.

### D5. `record_turn` reduces a transcript to what the runner reads

A CLI transcript (`~/.claude/projects/<cwd>/<session>.jsonl`) writes one
line per content block, so one model call has several lines with the same
`message.id`; the last of them carries the call's final usage. The reader
groups by id, keeps the last usage and every `tool_use` name, and builds
the `result` event from the summed usage and the input of the
`StructuredOutput` call. Every other field goes: prompts, tool inputs,
tool results, `cwd`, timestamps. Strings pass through the same home
scrub as `record.sh`. A credential-shaped string or an IPv4 address in
what is left stops the command before it writes. The fixture goes to
`test/fixtures/loop/turns/`, next to `streams/`, which holds recordings of
probes rather than of loop turns. Reading from standard input lets
`ssh HOST cat PATH | mix lagrange.loop record_turn - NAME` do it in one
command and never copies the transcript to disk.

Rejected: a `record.sh` mode. `record.sh` drives a fresh CLI session; this
reads one that already ran, and the credential scan wants the same
code path as the test that checks it. Rejected: having the runner store the stream. The
`stream-json` the runner reads holds the prompt and tool results, and the
store keeps no streams today.

### D6. The rehearsal is a file the gate can compare

`rehearse CHANGE` writes a small repository under the system temp dir with
change `rehearsal` and one task (write `lib/a.ex`, gate `true`). It runs
`Runner.run/3` there with the real `Agent.Cli`, the cheapest model from
`Lagrange.Loop.Models`, and the default budget, then prints `Status` for the
loop. It writes the CLI version, the model, `git rev-parse
HEAD:packages/lagrange_loop/lib` of the working tree (or `git write-tree
--prefix` when that tree is dirty) and the status lines to
`openspec/changes/CHANGE/rehearsal.txt`. The `loop.rehearsal` step of
`Ops.Gates` reads the branch's `Change:` trailers, lists the diff's paths
against the base, and, when a path matches `runner.ex`, `prompt.ex`,
`status.ex` or `agent/`, compares the file's hash with `git write-tree
--prefix=packages/lagrange_loop/lib/` of the index. It costs one turn of
the cheapest model, against a deploy and a day of parked runs.

Rejected: an `integration_cli` test in `prepush` alone. It runs on a host
with a signed-in CLI, which the CI host is not, and it would not show the
status lines a person reads. Rejected: a hand-back line with no file. No
gate could read it.

## Reuse record

- `Lagrange.Loop.Agent.Stream` (`calls/1`, `peak/1`, `result/1`) gives the
  start and the output; no new reader.
- `Runner.keep/3` and `park_kept/5`, the blocked path of `coding-loop/FR-234`,
  park a stop.
- `Lagrange.Loop.Status` session rows carry the new figure; no new section.
- `Lagrange.Loop.Test.ScriptedAgent` (`calls:`, `note:`, `soft_note:`,
  `replay:`) scripts `coding-loop/FR-242/S1`, `S2`, `coding-loop/FR-243`
  and `coding-loop/FR-244/S2`. `usage_peak.jsonl` is the recording for
  `coding-loop/FR-244/S1`.
- `Lagrange.Loop.ReplayCli` replays the recorded server turn through the
  real `Agent.Cli` for `coding-loop/FR-242/S3` and `coding-loop/FR-245/S3`.
- `record.sh`'s home scrub, `Runner.run/3`, `Lagrange.Loop.Models` and
  `Status` make the recorder and the rehearsal; `Ops.Gates` takes the step.
- Candidates for a shared helper: `Gatehouse` usage readers (none read agent
  streams) and `Lagrange.Loop.Accounts` (reads limits, not usage). No second
  consumer, so nothing is extracted.

## Enforcement

`coding-loop/FR-242` and `coding-loop/FR-243` in
`packages/lagrange_loop/test/lagrange/loop/stopped_short_test.exs`, and
`coding-loop/FR-242/S3` in `recorded_turn_test.exs`;
`coding-loop/FR-245` in `record_turn_test.exs`; `coding-loop/FR-246/S1`
and `S2` in `ops/test/gates/loop_rehearsal_test.exs` and the
`loop.rehearsal` precommit step, `S3` in `rehearse_test.exs`
(`integration_cli`);
`coding-loop/FR-244` in
`packages/lagrange_loop/test/lagrange/loop/turn_figures_test.exs`. The
existing `soft_limit_test.exs` (`coding-loop/FR-053`, `coding-loop/FR-234`)
and `status_metrics_test.exs` (`coding-loop/FR-034`) must stay green
unchanged. They script calls past the soft share, so D1 does not reach them.
