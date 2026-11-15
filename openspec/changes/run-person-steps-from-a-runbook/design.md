## Context

See proposal.md, Why. Person steps today are shell scripts the
orchestrator writes per case. Hooks already refuse protected paths and
person-gated commands by actor.

## Goals / Non-Goals

**Goals:** the same steps run the same way every time, stop at the first
failure, and leave a log a person can read.

**Non-Goals:** more power for any actor.

## Decisions

- **D1. A step list, not a script.** The runbook is a plain file of one
  step per line, `kind arguments`. The runner is Elixir, runs each step as
  one command without a shell string join, and checks its exit code.
  *Alternative:* a template for bash with `set -e`. Rejected: the `if`
  and pipes still hide a failure.
- **D2. Trailers in one paragraph.** The `commit` step builds the message
  itself so `Approved-By` lines sit in the last paragraph with `Change:`
  and `Co-Authored-By:`, which `git interpret-trailers` reads.
- **D3. Stop first.** The first non-zero step ends the run. `check` exists
  so a person's own gate command (for example `mix precommit`) can stop
  the `push` after it.
- **D4. Log shape.** One line per step: step number, kind, exit code,
  seconds, written beside the run's journal; the summary line goes to
  stdout last.
