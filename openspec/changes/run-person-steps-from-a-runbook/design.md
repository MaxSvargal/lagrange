## Context

See proposal.md, Why. Person steps today are shell scripts the
orchestrator writes per case. Hooks already refuse protected paths and
person-gated commands by actor.

## Goals / Non-Goals

**Goals:** the same steps run the same way every time, stop at the first
failure, and leave a log a person can read.

**Non-Goals:** more power for any actor.

## Evidence

MEASURED 2026-11-26 on 130.17.17.61 as dev1, read only, the acceptance
scripts of that day under `~/lanes` (lines; checks of the tip by
`rev-parse` or `EXPECTED`; `Approved-By` lines; `git push`; `ls-remote`):

| Script | Lines | Tip checks | Trailer lines | Push | ls-remote |
| --- | --- | --- | --- | --- | --- |
| `rspgfix-accept/accept.sh` | 29 | 4 | 1 | 1 | 3 |
| `kitaccept-1126/accept.sh` | 56 | 2 | 1 | 1 | 3 |
| `rs08d-work/accept.sh` | 38 | 5 | 1 | 1 | 3 |
| `mergewave5-accept/accept.sh` | 70 | 9 | 1 | 1 | 3 |
| `rswave5-accept/accept.sh` | 56 | 5 | 2 | 1 | 3 |

Each one: `unset GATEHOUSE_ACTOR`, read the branch tip with `git
ls-remote`, compare it with an expected sha, add a detached worktree,
`git apply --index` a patch, compare `git diff --cached --name-only` with
the one expected path, commit with `Change:`, `Approved-By: person`,
`Approval-Rule:` and `Person:` trailers, push `HEAD:refs/heads/BRANCH`,
and compare the remote head with the local one (`rspgfix-accept/accept.sh`,
lines 5 to 29, read). 249 lines in all, for five acceptances.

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
- **D5. Accept is a packet first.** `mix gatehouse.person.accept BRANCH
  --patch DIR --expect-tip SHA` reads DIR's `*.patch` files in name order
  and its `MANIFEST` (`Change:`, `Subject:`, `Body:`, `Rule:`, `Paths:`,
  `Approval-Rule:` lines per patch), applies them on a throwaway worktree
  at the expected tip, and writes `DIR/packet.md`: per change directory
  the diff stat, the diff, the rules the manifest names and the output of
  `openspec validate CHANGE --strict`. A tip that is not SHA, a patch that
  does not apply, or a staged path outside its change directory and the
  manifest's `Paths:` stops it before any commit. *Alternative:* a
  runbook template per acceptance. Rejected: the five scripts differ only
  in data, which the manifest holds.
- **D6. One commit per change directory, then proof.** With `--yes` the
  task commits each change directory alone (the readonly lint reads one
  change directory per person commit) with the trailers of D2, pushes
  `HEAD:refs/heads/BRANCH` once with no force, then `git ls-remote` must
  print the local head; otherwise it exits 5 naming both. It refuses to
  start when `GATEHOUSE_ACTOR` or `GATEHOUSE_LOOP` names an agent, a runner
  or a loop, so no agent session can write a person commit through it.
