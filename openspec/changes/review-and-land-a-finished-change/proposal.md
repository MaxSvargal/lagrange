## Why

`run-a-change-through-a-coding-loop` stops at a branch whose tasks
converged; someone still has to judge the change and merge it. Since
2026-11-05 nobody reads the code
(`keep-people-on-the-specs-and-agents-on-the-code`), so the loop must have
the whole change judged by another agent and land it on the base itself,
and two changes that finish together must not turn the base red. A
change request the core parks on a person can mostly be decided by the
same reviewer within limits, so a person sees only the exceptions. This
change comes after the core, whose runs it finishes, and after
`keep-people-on-the-specs-and-agents-on-the-code`, whose runner actor
and amended principle let a runner merge what no person read.

## What Changes

- **A reviewing agent judges the whole change.** After the last task
  and the radius's finish commands, a fresh session on the `reviewer:`
  model of the change's radius (by default the fallback model) with only
  Read, Grep and Glob judges the diff against the
  proposal, tasks, specifications and contract, and answers `pass`,
  `block` or `unknown` as JSON; its findings go back to a coder as a
  repair. `status` shows whether its findings get acted on.
- **The reviewer decides a change request.** Deterministic checks first,
  then the reviewer on the model that did not write it; an accepted
  request is applied in one runner commit with a `Reviewed-by:` trailer
  and the task resumes. The person decides the escalation exceptions,
  the orchestrator the rest first, and breakers take requests from the
  reviewer until the person lifts them (`coding-loop/FR-035`,
  `coding-loop/FR-036`), with `scr list` and `scr revert`.
- **The runner archives.** It runs the radius's `finish:` commands (a
  mutation run for `critical`), then archives the change with its lock in
  one runner commit.
- **Branches land one at a time.** The runner rebases the branch, runs
  the finish gate and moves the base in one compare-and-swap, so a base
  that moved since the rebase is rebased on and graded again; it records
  the landed head with its tree hash (`coding-loop/FR-032`). Each change
  lands as one `--no-ff` merge commit, so a change is one commit to read
  or revert. A conflict
  or a red gate goes to a repair, then parks with an ask. It pushes only
  when the product says so. A plan lands the same way.
- **One review record per landed change** (`coding-loop/FR-043`), read
  and written from the approving chat or any chat through the loop's MCP
  tools, from the command line (`results`, `accept`, `reject --reason`,
  `comment`), and in git as a note on the merge commit. Agents and the
  orchestrator comment; only the person accepts and rejects. Most changes are reviewed after they land;
  a `critical` change waits for a person's accept. A comment becomes a
  follow-up draft.
- **A rejection reverts the change** (`coding-loop/FR-044`), or starts a
  fix run with the reason when a landed change already depends on it.
- **The start knows a landed base.** `coding-loop/FR-021` reads a
  recorded head as a green base and refuses a `critical` change whose
  finish runs no mutants.
- **The runner cleans up** the worktrees and branches it made, and `gc`
  finds what a crash left.

## Non-Goals

- A person having to read the diff before a `contained` or `coupled`
  change lands.
- Pushing by default: publishing is outward-facing.
- Starting a loop when a change is approved
  (`start-a-loop-when-a-change-is-approved`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-019`, `coding-loop/FR-020`,
  `coding-loop/FR-026`, `coding-loop/FR-032`, `coding-loop/FR-035`,
  `coding-loop/FR-036`, `coding-loop/FR-043` and `coding-loop/FR-044`;
  modifies `coding-loop/FR-021`.

## Impact

- `packages/lagrange_loop`: the reviewer role, the finish, the landing
  swap and recorded heads, the change-request review and breakers, `gc`,
  `scr list` and `scr revert`, the review record with `results`,
  `accept`, `reject` and `comment` and its git notes; `loop:` keys `finish`, `review_rounds`,
  `finish_repairs`, `push` and `scr_daily`.
- `packages/gatehouse`: the moduledoc of `Gatehouse.Mutation` stops saying
  "never a gate", since a finish command may now be a mutation run.

## Consumers

- RESHER: replaces `scripts/pawl.sh` and `pawl.conf.sh` after its change
  151, and its `docs/agents/` loop instructions point at
  `mix lagrange.loop`; its ADR 0012 is superseded by a person. Escape
  hatch: keep running `pawl`.
- axonn, Reelsberry. Cost: none until they adopt the package.
