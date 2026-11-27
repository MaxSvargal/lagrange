## Why

In one orchestrator session, 14 ad hoc bash scripts carried person steps
(commit with approval trailers, merge, push, queue a prepush). One of them
pushed and queued a red tree: a check it ran was refused, and the script,
with no `set -e`, went on. Each script is a fresh chance to drop a guard,
split a trailer paragraph, or skip a log line.

A person step a runbook would carry is the answer to a parked run, at `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:966`.

Extended 2026-11-26 (lane archdrafts-1126) after the owner approved the
proposal "person commits by one command" (translated: "Yes, apply them
all"). The scripts are still written by hand, one per acceptance: on
2026-11-26 five of them (`rspgfix-accept`, `kitaccept-1126`, `rs08d`,
`mergewave5-accept`, `rswave5-accept`, 29 to 70 lines each) repeat the
same five steps: check the branch tip against an expected sha, apply a
patch, check the staged paths, commit with the person trailers, push, and
read the remote back with `git ls-remote` (design.md, Evidence). Each KEEP
row of a RESHER inventory and each SCR acceptance costs one such script.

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
- **An acceptance is one command with a review packet
  (`coding-loop/FR-964`).** `mix gatehouse.person.accept BRANCH --patch DIR
  --expect-tip SHA` checks the branch tip on its remote, applies each patch
  of DIR on a throwaway worktree at that tip, groups the staged paths by
  change directory, refuses a path outside a change directory or the
  patch manifest's `Paths:`, and writes a review packet: per change
  directory the diff, the files and the rules the patch says it satisfies
  (`Rule:` lines of the manifest), with `openspec validate --strict` of
  each change. Without `--yes` it stops there. It refuses to run when
  `GATEHOUSE_ACTOR` or `GATEHOUSE_LOOP` names an agent, runner or loop.
- **It writes one person commit per change directory and proves the push
  (`coding-loop/FR-965`).** With `--yes` it commits each change
  directory's paths alone, with the message the manifest gives and the
  trailers `Change:`, `Approved-By: person`, `Approval-Rule:` and
  `Person:` in the last paragraph, pushes the branch once without a
  force, and reads the remote back: a remote head that is not the local
  head exits non-zero naming both.

## Non-Goals

- Widening who may approve. The runbook runs under the actor that started
  it; a step the actor may not take (a person gate, a protected path) is
  refused as it is today, and the standing permission rules of
  `run-a-person-gated-command-after-a-chat-answer` still decide.
- A general shell. Steps are the five kinds above; no arbitrary command
  outside a `check`.
- Pushing without the grant `push` already needs.
- Routing the person items to a person: `queue-each-person-step-for-the-person-or-a-granted-session`
  (approved) opens them; this change is what a person or a granted
  session runs to answer one.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-472`, `coding-loop/FR-964` and
  `coding-loop/FR-965` (added).

## Metric

- Ad hoc person bash scripts per orchestrator session: 14 on 2026-11-15;
  target 0, falsified by a person step run by a script file outside a
  runbook in a session log.
- Red trees pushed after a refused check: 1 on 2026-11-15; target 0
  (`coding-loop/FR-472/S1`).
- `accept_scripts`: hand `accept.sh` files written per day. Baseline 5 on
  2026-11-26. Target 0 two weeks after task 1.3 lands, falsified by a
  lane report that names a new `accept.sh`.

## Impact

- gatehouse: `mix gatehouse.person`, its runbook reader and step log;
  `mix gatehouse.person.accept` and a new `Gatehouse.PersonAccept`.
- The orchestrator skill names the commands instead of a script; the lane
  protocol's person patch section names the manifest lines.
- Depends on `run-a-person-gated-command-after-a-chat-answer` for who may
  run person-gated steps.
- Tests: `packages/gatehouse/test/gatehouse/person_runbook_test.exs` and
  `packages/gatehouse/test/gatehouse/person_accept_test.exs` (new).

The app touched is `gatehouse`. No `lagrange_host` role and no resource
module is touched.

## Open Questions

- One commit per change directory, or one per patch? Options: (a) per
  change directory, as the readonly lint wants one change directory per
  person commit; (b) per patch file. Recommendation: (a); a patch that
  spans two directories is split, and the packet shows it.
- Should `--yes` be allowed in a non-interactive run? Options: (a) yes,
  the packet file is the review; (b) require a terminal. Recommendation:
  (a), the orchestrator runs it under standing permission after the
  person read the packet, as the scripts are run today.
