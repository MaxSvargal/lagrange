## Why

`run-a-change-through-a-coding-loop` stops at a branch whose tasks
converged; someone still has to judge the change and merge it. Since
2026-11-05 nobody reads the code
(`keep-people-on-the-specs-and-agents-on-the-code`), so the loop must have
the whole change judged by another agent and land it on the base itself,
and two changes that finish together must not turn the base red. This
change comes after the core, whose runs it finishes, and after
`keep-people-on-the-specs-and-agents-on-the-code`, whose runner actor
and amended principle let a runner merge what no person read.

## What Changes

- **A reviewing agent judges the whole change.** After the last task a
  fresh session that cannot write, on another model for a `critical`
  change, judges the diff against the proposal, tasks, specifications and
  contract; its findings go back to a coder as a repair.
- **The runner archives.** It runs the radius's `finish:` commands (a
  mutation run for `critical`), then archives the change with its lock in
  one runner commit.
- **Branches land one at a time.** Under the repository's merge lock the
  runner rebases the branch, runs the finish gate, fast-forwards the base
  and records the head with its tree hash (`coding-loop/FR-032`). A
  conflict or a red gate goes to a repair, then parks with an ask. It
  pushes only when the product says so. Later drafts land plans, a
  steward's drafts and reverts the same way.
- **The start knows a landed base.** `coding-loop/FR-021` reads a
  recorded head as a green base and refuses a `critical` change whose
  finish runs no mutants.
- **The runner cleans up** the worktrees and branches it made, and `gc`
  finds what a crash left.

## Non-Goals

- A person reading the diff.
- Pushing by default: publishing is outward-facing.
- Starting a loop when a change is approved
  (`start-a-loop-when-a-change-is-approved`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-019`, `coding-loop/FR-020`,
  `coding-loop/FR-026` and `coding-loop/FR-032`; modifies
  `coding-loop/FR-021`.

## Impact

- `packages/lagrange_loop`: the reviewer role, the finish, the merge lock
  and recorded heads, `gc`; `loop:` keys `finish`, `review_rounds`,
  `finish_repairs` and `push`.
- `packages/gatehouse`: the moduledoc of `Gatehouse.Mutation` stops saying
  "never a gate", since a finish command may now be a mutation run.

## Consumers

- RESHER: replaces `scripts/pawl.sh` and `pawl.conf.sh` after its change
  151, and its `docs/agents/` loop instructions point at
  `mix lagrange.loop`; its ADR 0012 is superseded by a person. Escape
  hatch: keep running `pawl`.
- axonn, Reelsberry. Cost: none until they adopt the package.
