## Why

Running about 15 lanes on 2026-11-06 showed two places where a lane's
lifecycle depends on an agent or a person doing many things right:

- **Starting a lane is five manual steps.** `git worktree add` with a
  branch name typed by hand, cloning `deps/` and `_build/` with
  `cp -Rc`, linking `openspec/schemas`, reserving requirement ids, and
  picking the branch's name. A step skipped shows up much later: a lane
  without deps compiles everything, a lane without ids collides at the
  trial merge, a lane on an odd branch name escapes the prune. A half-done
  start cannot be resumed by running it again, because nothing checks
  what was already done. Removing a lane is equally by hand, and `git
  worktree remove --force` is one keystroke from losing work.
- **A refused tool call loses the hand-back.** The lane protocol
  (`coding-loop/FR-147`) has the lane end with a hand-back in its final
  message. When the agent's last tool call is refused (a permission
  prompt in an unattended session, a hook), it ends with no message at
  all, and the orchestrator has to resume each such lane only to ask for
  its report. Most of the report is already in git and in the verdict
  record; the rest (decisions, open questions) existed only in the
  agent's head.

## What Changes

- **A lane starts with `mix gatehouse.lane.new NAME`** (`testing/FR-1109`),
  which landed after this draft was written and does the five steps
  above. This change adds no start of its own.
- **`mix gatehouse.lane.stop NAME` (`coding-loop/FR-152`).**
  It removes the lane's worktree and branch when the base holds the
  lane's work, or when the lane has none, and the worktree is clean,
  never with `--force` or `-D`. Otherwise it refuses and names the
  commits the base lacks or the unclean paths.
- **A hand-back report the lane's state writes (`coding-loop/FR-153`).**
  Each lane has a report file in its worktree's private git directory,
  outside every commit. `mix gatehouse.lane.report` derives it from git
  and the verdict record alone: head, base, commits, uncommitted paths,
  tasks ticked with their verify, fault-injection and caught-by lines,
  ids added, and the verdicts recorded for the head's tree. `mix
  gatehouse.lane.note KIND TEXT` adds the agent's decisions and
  questions to it as they are made. `mix gatehouse.handback` writes it on
  every exit.
- **The skills use them (`coding-loop/FR-154`).** The orchestrator
  starts and stops lanes with the commands and reads a finished lane's
  report instead of resuming it; the lane protocol notes each decision
  and question when it is made.

## Non-Goals

- Deciding what a lane works on or how many run. Batching and admission
  are not this change's.
- Landing. `land-every-lane-through-one-queue` owns it; this change ends
  at the report.
- Pruning lanes in bulk. `mix gatehouse.lanes.prune`
  (`testing/FR-1060`) stays; `lane.stop` is the one-lane, explicit form
  and uses the same held-and-clean test.
- Changing the hand-back's fields. The report has the fields
  `lagrange-lane-protocol/references/handback.md` lists.
- Recovering a lane's work from a removed worktree. A stop that removes
  nothing unheld makes that unnecessary.

## Metric

- Lanes resumed only to obtain a report: several on 2026-11-06 (not
  counted); target 0.

## Risks and decided questions

- **Q1. Where does the report live?** In the worktree's private git
  directory (`git rev-parse --git-dir`), so it is never untracked, never
  committed, and gone with the worktree. Decided (orchestrator,
  2026-11-06): that place; the orchestrator reads it before it stops the
  lane, and the landing queue copies the findings it needs into its own
  record.
- **Q2. May `lane.stop` remove a lane that has commits the base lacks
  when a person asks?** Decided (orchestrator, 2026-11-06): no flag for
  it. A person who wants that work gone runs `git worktree remove` and
  `git branch -D` themselves; the command's promise is that it never
  loses work.
- Risk: an agent forgets to note a decision before its call is refused.
  The derived part of the report still holds everything git knows, and
  the protocol asks for notes as they are made, not at the end.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop` (created by `run-a-change-through-a-coding-loop`): adds
  `coding-loop/FR-152` to `coding-loop/FR-154`.

## Impact

- `packages/gatehouse`: new `Gatehouse.LaneReport` (the file's place,
  the git, verdict and note fields) and `mix gatehouse.lane.note`; `mix
  gatehouse.handback` (from `hand-back-a-lane-after-a-trial-merge`)
  writes through it.
- `packages/gatehouse_openspec`, which depends on `gatehouse` and so can
  read both: new `Gatehouse.OpenSpec.Lane`, `mix gatehouse.lane.stop` and `mix
  gatehouse.lane.report`; they call the prune's test
  (`keep-lanes-from-filling-the-disk`) and `Gatehouse.OpenSpec.TaskLedger`.
- `packages/gatehouse_openspec/priv/claude_plugin/skills/`: the
  orchestrator's `references/lanes.md`, the lane protocol's `SKILL.md`
  and `references/handback.md`.

## Consumers

- RESHER and Axonn orchestrators start their lanes by hand today with the
  same five steps. Cost: two mix tasks in `gatehouse_openspec` and one in `gatehouse`. Escape hatch:
  every step stays a plain git or mix command a person can run alone.
