## Why

In one orchestrator session, 14 ad hoc bash scripts carried person steps
(commit with approval trailers, merge, push, queue a prepush). One of them
pushed and queued a red tree: a check it ran was refused, and the script,
with no `set -e`, went on. Each script is a fresh chance to drop a guard,
split a trailer paragraph, or skip a log line.

A person step a runbook would carry is the answer to a parked run, at `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:966`.

## What Changes

- **A runbook command.** `mix gatehouse.person RUNBOOK` runs a declared
  step list from a file. Step kinds: `commit` (message with `Approved-By`
  trailers written in one paragraph), `merge`, `push`, `prepush` (queue a
  run) and `check` (a named command that must exit 0)
  (`coding-loop/FR-472`).
- **It stops at the first failed check or step.** No later step runs; the
  command exits non-zero naming the step.
- **It logs and summarizes.** Each step is logged with its exit code, and
  the command prints one summary line (`ok 5/5` or `stopped at step 3
  check: exit 2`).

## Evidence

- MEASURED 2026-11-22 from `~/.claude/orchestrator/decisions.tsv` on the
  operator's Mac, rows dated 2026-11-20 to 22: 132 of 769 orchestrator
  decisions were person items or person commits. Each `contract.yaml` edit
  or person commit went through a terminal tab of the main session,
  because agents are refused them by design. On the same days a pre-push
  refusal hid behind `| tail` with rc 0, and two person branches were
  reported pushed but were absent from the remote.
  `cut-the-orchestrators-load-found-on-1122` builds on this runbook:
  `coding-loop/FR-762` lets an agent prepare a lane's steps for one shown
  command, and `coding-loop/FR-761` makes the `push` step read the remote
  ref back.

## Non-Goals

- Widening who may approve. The runbook runs under the actor that started
  it; a step the actor may not take (a person gate, a protected path) is
  refused as it is today, and the standing permission rules of
  `run-a-person-gated-command-after-a-chat-answer` still decide.
- A general shell. Steps are the five kinds above; no arbitrary command
  outside a `check`.
- Pushing without the grant `push` already needs.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-472` (added).

## Metric

- Ad hoc person bash scripts per orchestrator session: 14 on 2026-11-15;
  target 0, falsified by a person step run by a script file outside a
  runbook in a session log.
- Red trees pushed after a refused check: 1 on 2026-11-15; target 0
  (`coding-loop/FR-472/S1`).

## Impact

- gatehouse: `mix gatehouse.person`, its runbook reader and step log.
- The orchestrator skill names the command instead of a script.
- Depends on `run-a-person-gated-command-after-a-chat-answer` for who may
  run person-gated steps.
