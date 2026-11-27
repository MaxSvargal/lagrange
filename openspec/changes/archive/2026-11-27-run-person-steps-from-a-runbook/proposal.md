## Why

In one orchestrator session, 14 ad hoc bash scripts carried person steps
(commit with approval trailers, merge, push, queue a prepush). One of them
pushed and queued a red tree: a check it ran was refused, and the script,
with no `set -e`, went on. Each script is a fresh chance to drop a guard,
split a trailer paragraph, or skip a log line.

A person step a runbook would carry is the answer to a parked run, at `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:966`.

On 2026-11-21 the owner asked for the next half: the orchestrator writes a
person script under its scratchpad, then opens a terminal tab and runs it by
hand, one tab per script, and nothing records which script ran, how it
ended, or whether two ran at once against the same checkout. The owner wants
one runner that takes approved person steps from a queue in order, runs each
once, records its exit and output, never runs two at once, and refuses a
step no one approved.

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
- **A queue with approval** (`coding-loop/FR-686`). `mix gatehouse.person
  queue add RUNBOOK` puts a runbook in the queue's `pending/`. `mix
  gatehouse.person queue approve NAME`, which the orchestrator or a person
  may run and an agent or the runner may not, moves it to `approved/` under
  a sequence number and writes a marker beside it with the runbook's sha256,
  the approving actor and the time.
- **One runner, each item once** (`coding-loop/FR-687`). `mix
  gatehouse.person queue run` takes the approved items in sequence order,
  refuses one without a marker or whose digest changed (it moves to
  `refused/` with the reason and nothing in it runs), moves each to `done/`
  before it runs it, and records its exit, output and times there. A second
  runner exits at once while one holds the queue. `queue install` writes
  and loads a LaunchAgent that runs it when `approved/` changes and every
  minute.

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
- Proof of who approved. The marker records the actor the environment
  names; on one account the queue's directories are the boundary, not a
  signature (design D6).
- Rerunning a lost item. An item the runner started and did not finish
  stays `lost`; a person adds it again.
- Installing the LaunchAgent on the owner's workstation: a person step.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-472`, `coding-loop/FR-686` and
  `coding-loop/FR-687` (added).

## Metric

- Ad hoc person bash scripts per orchestrator session: 14 on 2026-11-15;
  target 0, falsified by a person step run by a script file outside a
  runbook in a session log.
- Red trees pushed after a refused check: 1 on 2026-11-15; target 0
  (`coding-loop/FR-472/S1`).
- Person steps run from a terminal tab per orchestrator session: target 0
  after the LaunchAgent is installed, falsified by a session log that opens
  a tab to run a person script.

## Impact

- gatehouse: `mix gatehouse.person`, its runbook reader and step log, the
  queue (`Gatehouse.Person.Queue`) and its LaunchAgent.
- The orchestrator skill names the command instead of a script.
- Depends on `run-a-person-gated-command-after-a-chat-answer` for who may
  run person-gated steps.
