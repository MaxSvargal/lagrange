## Context

A person-gated command is one the person must answer for: the loop's
`accept`, `reject`, `seen`, `resume --scr`, `resume --budget`,
`resume --rule`, `run --spend-reserve`, `scr revert`, and
`gatehouse.openspec.approve` with `--by person`. Today the orchestrator
skill forbids the orchestrator from calling them and the turn ends with
the command for the person to paste. The person has already decided in
chat; the paste is friction, and a guard that refuses the command after
the person said yes teaches the orchestrator to route around the guard.

A Claude Code `PreToolUse` hook receives, as JSON on stdin, the tool
name, `tool_input` (for Bash, `command`), `cwd`, `session_id`,
`transcript_path`, and `agent_id` when a subagent makes the call. It may
answer with `permissionDecision` `allow`, `deny` or `ask`. The session
transcript is a JSONL file: a person's message is a `user` line holding
text, a tool result is a `user` line holding a `tool_result` block, and
`AskUserQuestion` is an assistant `tool_use` block whose result block
names the chosen option per question. `Gatehouse.OpenSpec.Sessions.Transcript`
already reads these shapes for the answer times of questions.

## Decisions

### D1. Who may run: only the main session

The orchestrator is the main chat session. The hook knows a call is not
the main session's when the input holds `agent_id` (a subagent) or the
environment holds `GATEHOUSE_ACTOR` `agent` or `runner` (a loop session
or the runner, `verification/FR-1003`). Both are refused whatever the
transcript or the permissions say. The answer and the permission are
the person's, not a capability a delegate inherits.

### D2. The answer is bound to one command by a digest

The digest is the first 12 hex characters of the SHA-256 of the tool
input's `command`, byte for byte. A question grants a command only when
its text holds that command and the token `cmd:<digest>`. The digest
makes a changed command line a different command; the command text in
the question makes the person see what they approve. A question that
holds two digests grants nothing (it is ambiguous). The option that
approves is labelled exactly `Yes, run it`; any other label, or no
answer yet, grants nothing.

The refusal message prints the question line to ask, with the digest
filled in, so the orchestrator never computes it by hand. The skill's
reference prints the same recipe for planning ahead:
`printf '%s' "$COMMAND" | shasum -a 256 | cut -c1-12`.

### D3. Freshness: after the person's latest message

A grant is the last `AskUserQuestion` result after the last `user` line
that holds text. A new message from the person ends every earlier
answer: the conversation moved, and the person may have changed their
mind. Alternative: a time limit (rejected: a clock says nothing about
whether the person has since said something else).

### D4. One answer, one run

The hook, on allowing, appends a row
`time<TAB>session<TAB>tool_use_id<TAB>digest<TAB>authority<TAB>verb` to
`<git-common-dir>/gatehouse/command-runs.tsv`, the file every worktree of
the checkout shares (the place `Gatehouse.OpenSpec.IdReservations` and
the verdict record already use). A later call with the same
`tool_use_id` and digest is a replay and is refused. `authority` is
`answer:<tool_use_id>` or `permission:<id>`. The row holds the first two
words of the command (the verb), never the whole line: a command line
may carry a secret. The row is spent when the hook allows, not when the
command succeeds; a command that another hook then denies spends its
answer and the orchestrator asks again. Alternative: spend it in a
`PostToolUse` hook (rejected: a second hook and a state between them for
a rare case, and asking again is cheap).

### D5. Standing permissions are the person's file

`openspec: [standing_permissions:]` in `.gatehouse.exs` lists entries
`%{id:, command:, recorded:}`, where `command` is a list of words that
begin a gated command. `.gatehouse.exs` is read-only to an agent
(`verification/FR-1003`), so an entry is a person's. A permission
covers a gated command the main session runs with no question, and the
row's authority is `permission:<id>`. It never covers a subagent or a
loop session (D1). The owner's cross-repository permissions file is not
read by the hook; the orchestrator may follow it, and then the hook
refuses and the answer path or the terminal fallback applies.

### D6. What is gated: words at a command position

`openspec: [person_gated:]` lists word sequences, for example
`["mix", "lagrange.loop", "accept"]`. A command is gated when, at a
command position (the start of the command, or after `;`, `&&`, `||`,
`|` or a newline, past leading `VAR=value` words), its words begin with
a listed sequence. `echo "mix lagrange.loop accept"`, `grep accept
log` and `cat mix.lock` are not gated: this is not a text guard in the
sense of `verification/FR-1052`, which forbids refusing a read because a
word appears in its text. The default list is empty; a person adds the
commands they want gated. Push and production deploys stay out
(Non-Goals).

### D7. The hook reads an exported copy of the settings

Reading `.gatehouse.exs` needs the Elixir runtime, too slow for every
Bash call. `session-start.sh` writes `_build/gatehouse_person_gate.json`
(the gated sequences and the permissions) with the hash of
`.gatehouse.exs`; `person-gate.sh` reads it with `jq`. When the hash no
longer matches, the hook runs `mix gatehouse.openspec.gate_export` once
to rewrite it. When there is no `.gatehouse.exs`, the hook passes.

### D8. Commits under a grant carry the trailer

A gated command that commits (`git commit`, or the approve task with
`--commit`) ends with `Approved-By: person` when the authority is an
answer, `Approved-By: orchestrator` when it is a permission. The hook
refuses a gated `git commit` whose message lacks the matching trailer,
naming it. The approve task writes its own trailers
(`Gatehouse.OpenSpec.Approve`), unchanged.

### D9. The terminal-tab fallback is a process step, not a hook

A hook cannot allow what another hook denies. When a guard the plugin
does not own still refuses an answered command, the orchestrator runs
the command in the person's terminal tab (the desktop app's terminal
tool, the person's own shell), only after the per-command yes of D2, and
logs the run as it logs a hook-allowed one. This is today's fallback;
the hook is the way out of needing it for the plugin's own guards.

### D10. Path lists bind their own repository

`path-in-repo.sh LIST_FILE PATH` resolves PATH to an absolute path
through `..` and symlinks (the nearest existing ancestor when PATH does
not exist yet) and exits 0 when it lies in any checkout of the
repository whose git common directory holds LIST_FILE, otherwise 1.
"Any checkout" keeps the product's own worktrees protected, so a lane
worktree under the product is guarded as the main checkout is. A guard
calls it before it matches a pattern, so a foreign path never matches.
`contract-guard.sh` calls it with the project's `.gatehouse.exs`.
Alternative: compare the path's top-level directory with the session's
project directory (rejected: a lane worktree has another top level than
the main checkout it belongs to).

## Reuse record

- `Gatehouse.OpenSpec.Sessions.Transcript` for the transcript line
  shapes of `AskUserQuestion` calls and results; the hook reads the same
  shapes with `jq`, and its test fixtures are lines that module parses.
- `gate-lib.sh` (`is_commit`, `commit_dir`, `gated_root`,
  `verdict_record`): the checkout lookup and the git common directory
  record location.
- `Gatehouse.Actor` and `GATEHOUSE_ACTOR` for the loop actors;
  `.gatehouse.exs` read-only to an agent (`verification/FR-1003`).
- `Gatehouse.OpenSpec.IdReservations` for the shared record under the git
  common directory; `Gatehouse.OpenSpec.Approve` trailers.
- `contract-guard.sh` as the first caller of the scope check, and
  `mix gatehouse.hooks.check` (`verification/FR-1052`) whose corpus gains
  the gated words.
- `session-start.sh` for the exported settings beside its stamp.

## Risks / Trade-offs

- **The hook allows a command the person did not read closely.** The
  question holds the command text; the person answers a named, visible
  command. Not a new trust: the person already pasted these commands.
- **A forged answer in the transcript.** The transcript is written by the
  harness; an agent has no tool that writes it. A subagent is refused
  anyway (D1).
- **The shell-word split is approximate**, as in
  `keep-agent-hooks-on-their-own-checkout` D1. A hidden gated command
  (built with `eval`, or a script file) is not seen; the failure is to
  allow what no list caught, never to allow a listed command without an
  answer. A person who needs more lists the wrapper too.
- **An answer spent by a command another hook denied** (D4): asking
  again costs one question.

## Enforcement

`verification/FR-1139` to `FR-1141` are tested over fixture transcripts,
fixture settings and fixture checkouts in
`packages/gatehouse_openspec/test/claude_plugin_person_gate_test.exs` and
`claude_plugin_path_scope_test.exs`, run through the same harness as
`claude_plugin_test.exs`. `coding-loop/FR-195` is tested by reading the
skill's files and by running the digest recipe the skill prints against
the hook.

## Open Questions

None blocking. Noted for the person:

- The owner's cross-repository permissions file
  (`~/.claude/standing-permissions.md`) is not read by the hook (D5). A
  later change may export it into the same JSON.
- The default `person_gated:` list is empty (D6). The person lists the
  commands to gate and the first permissions (task 3.2), because an
  agent cannot edit `.gatehouse.exs`.
