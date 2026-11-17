## Why

The lane protocol tells every lane agent "Never push. Never `git push`,
never a force, never a branch delete on a remote. Pushing is a person's
act" (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md:30`).
The rule sits in the Git section. A lane brief that says "the orchestrator requests the push
of your lane branch to `server`" contradicts that rule, and the agent
follows the standing rule: it hands back unpushed. So on 2026-11-16 the
orchestrator pushed every lane branch by hand (reported by the owner in
that session; not counted, so no number is claimed). Each hand push is a
turn of the orchestrator, a chance to push the wrong ref, and a lane that
sits unseen on a workstation until someone notices.

The decision to push is not an agent's judgment: the conditions are
mechanical (the branch is a lane branch, the tree is committed, the commit
gate passed on this tree) and the target is fixed (the lane's own branch
on `server`). A rule that an agent must weigh against another rule fails
at the weighing. A command that checks the conditions and pushes only the
one allowed ref takes the weighing away.

## What Changes

- **`mix gatehouse.lane.push [PATH]`** (`coding-loop/FR-495`,
  `Gatehouse.OpenSpec.LanePush`). It refuses, naming the fix and pushing
  nothing, unless HEAD is on a `lane/*` branch (never `main`, `master`,
  another prefix or a detached head), the worktree has no uncommitted or
  untracked file, and the verdict record (`testing/FR-1034`) holds an `ok`
  `precommit` verdict for HEAD's tree. Then it pushes `HEAD` to
  `refs/heads/<that lane branch>` on the remote `server` with one plain
  `git push`, never `--force`, never another remote or ref, and prints the
  hand-back block from the lane's report (`coding-loop/FR-153`) with the
  pushed head. A branch `server` holds that HEAD does not contain is
  refused, not rebased and not forced. Re-running on a pushed head
  prints the block again and exits 0.
- **The skills name it** (`coding-loop/FR-496`). The lane protocol ends a
  lane with the command and says that it is the requested push and that
  every other push stays forbidden; the orchestrator's lane reference
  stops pushing lane branches by hand and reads the pushed head from the
  lane's report.

## Non-Goals

- Landing on `main`: `mix lagrange.land` and `mix lagrange.ship` own it.
- Pushing to `origin` or any other remote, or any branch but the lane's:
  there is no flag for it.
- Rebasing or merging the base into a lane. A moved `server` branch is an
  orchestrator's decision, not the command's.
- Running a gate for the lane. The command reads the recorded verdict and
  tells the agent which command to run when it is missing.
- Changing the hand-back fields (`lagrange-lane-protocol/references/handback.md`).

## Metric

- Lane branches the orchestrator pushed by hand: every lane on 2026-11-16
  (not counted); target 0, falsified by one orchestrator push of a lane
  branch whose lane ended with a green `precommit` verdict.

## Risks and decided questions

- **Q1. Which verdict counts as "the last gate run is green"?** The
  `precommit` verdict of HEAD's tree. The lane protocol forbids
  `mix gatehouse.handback` and `mix prepush` in a lane, so `precommit` is
  the gate a lane runs, and the record is keyed by tree, so an amend that
  keeps the tree keeps the verdict. Recommended: this. Option: also accept
  a `handback` verdict, rejected because a lane never runs one.
- **Q2. Is a push from inside a tool a way around the push guard on agent
  tool calls?** The guard stops an agent from typing `git push`; this
  command is the one push that was asked for, it takes no ref or remote
  argument, and the git `pre-push` hook (`mix openspec.check`) still gates
  it. Decided by the owner's request of 2026-11-16.
- Risk: a lane whose `server` branch already moved. The command refuses
  with the branch's sha and leaves the choice to the orchestrator.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop` (created by `run-a-change-through-a-coding-loop`): adds
  `coding-loop/FR-495` and `coding-loop/FR-496`.

## Impact

- `packages/gatehouse_openspec`: new `Gatehouse.OpenSpec.LanePush`
  (checks, push and the printed block, reading `Gatehouse.OpenSpec.Lane`
  and `Gatehouse.Verdicts`) and `mix gatehouse.lane.push`.
- `packages/gatehouse_openspec/priv/claude_plugin/skills/`: the lane
  protocol's `SKILL.md` and `references/handback.md`, and the
  orchestrator's `references/lanes.md`.

## Consumers

- RESHER and Axonn lane agents get the same plugin skills. Cost: one mix
  task. Escape hatch: the orchestrator can still push a lane branch with
  plain git.
