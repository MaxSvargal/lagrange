## Why

On 2026-11-13 a local lane was already implementing
`keep-a-hosts-workspace-under-a-ceiling` when the server loop host
claimed the same change and started run 2681efd1 in loop bb0db5d4.
Two agents then worked on one change. The orchestrator had no platform
command to end that one loop. `mix lagrange.loop` offers `pause` (holds
every start, so it stops nothing and punishes every other loop),
`release [--force] CHANGE` (drops a claim but leaves the running run),
`priority` and `answer`. The orchestrator would have had to stop the
host's unit by hand over ssh and mend the loop's records, which breaks
the rule that every host step goes through a platform command.

## What Changes

- **`mix lagrange.loop stop --loop ID [--by orchestrator] [--reason TEXT]`
  (`coding-loop/FR-395`)** stops that loop's unit, keeps the run's
  worktree and commits on its branch, finishes the loop `stopped`,
  records an `intervention` event and leaves the claim held.
- **`--release`** also drops the claim, so the change is free for another
  checkout.
- **`--hold CHANGE` (`coding-loop/FR-396`)** places the `change:CHANGE`
  hold, so the watch does not claim or start CHANGE until `resume --change
  CHANGE`. It is for a change being worked outside the loop.
- **A stopped loop is not an orphan (`coding-loop/FR-397`).** Stopping a
  unit would otherwise look like the failure `coding-loop/FR-273`
  retries; the new outcome `stopped` keeps the watch from retrying it,
  and `log`, `status` and `metrics` show it.
- **Amendment: `pause --change NAME` (`coding-loop/FR-436`)** holds one
  change and stops the loops that run it, as `stop --release` does, and
  leaves every other change running. Before it, `pause --change X --by
  orchestrator` parsed, ignored `--change` and paused every start "by
  person".
- **Amendment: each subcommand takes only its own switches
  (`coding-loop/FR-437`).** One global switch list let a misspelled or
  foreign switch (`pause --chnage`, `inbox --json`) pass silently; now it
  exits 1 naming the switch and what the subcommand takes.
- **Amendment: `--by` is checked and recorded (`coding-loop/FR-438`)** on
  `pause` and `resume` in every form, as the hold's `by`, the lift's
  `lifted_by` and on the `intervention` event.

## Non-Goals

- Stopping the watch itself or every loop: `pause` and the init system
  stay for that.
- Removing a run's worktree or branch. Work is kept; `gc` removes what
  ended runs leave, by its own rules.
- Resuming a stopped run. The change starts again from its branch
  through the normal watch or `run --from LOOP`.
- Stopping a loop on another host. The command acts on the database and
  the units of the host profile it runs under.

## Metric

- Loops left running on a change another session is working on: one on
  2026-11-13 (stopped by hand); target 0 stopped by hand.

## Risks and decided questions

- **Q1. Does the stop need a hold or a release by default?** Decided
  (owner brief, 2026-11-13): neither. The default leaves the claim held so
  the change is not taken by a third party while the orchestrator
  decides; `--release` and `--hold` are explicit.
- **Q2. A stop that kills an agent in the middle of a task.** The
  uncommitted part of the task is lost with the process; commits stay.
  Accepted: the next start reads the branch as `--from LOOP` does.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-395` to `coding-loop/FR-397`.

## Impact

- `packages/lagrange_loop`: `Mix.Tasks.Lagrange.Loop` gains `stop` and
  its `--release`, `--hold`, `--reason` switches and usage text; a new
  `Lagrange.Loop.Stop` does the unit stop, the finish, the event, the
  claim and the hold, reusing `Claims.release/4`,
  `Lagrange.Loop.Store.Hold` and the `intervention` event; the `Loop`
  resource's `outcome` gains `stopped` (a migration of the constraint
  only); the watch's orphan check and `Status`/`Log`/`Health` read it.

## Consumers

- The orchestrator skill's loop references name the command in place of a
  by-hand ssh stop. No other product is affected; the escape hatch is the
  init system's own stop, as today.
