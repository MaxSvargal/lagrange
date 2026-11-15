## Why

A loop turn that runs as a pool user (`lagrange-as dev2`) leaves that user's processes behind when its loop unit stops: the user manager of the loop owner cannot signal another uid's processes, so the stop reports `Failed to kill control group ... Operation not permitted` and the processes live on. A `mix lagrange.upgrade` step, `mix deps.update lagrange`, has no deadline, so one stalled fetch holds a turn for ever. The evidence is in `design.md`, Context.

The pool user's turn starts through `packages/lagrange_host/priv/ansible/roles/toolchain/templates/lagrange-as.j2:73`, and the unbounded step is `packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex:7`.

## What Changes

- Stopping a loop unit ends every process its turns started as a pool user. The loop unit names the pool users it ran as and, on stop, kills what is tagged with the unit, through the same `lagrange-as` and the same sudoers rule that start a turn. The kill leaves another loop's processes of the same user alone.
- Every `mix lagrange.upgrade` step that fetches (`deps.update`, `deps.get`) runs under a deadline; a step that reaches it is killed with its process tree and reported as failed, naming the step, the deadline and the likely cause (git or network). The restore the task already runs after a failed step still runs.
- A step's git and Hex fetches fail fast instead of waiting on a prompt or a stalled transfer.

## Non-Goals

- A new sudoers rule, a new helper on the host, or a user manager for each pool user.
- A deadline on turns, on the canary build in `ops` (named in the design as a follow-up), or on steps other than the fetching ones of `mix lagrange.upgrade`.
- The `could not read Username` lines of the canary fetch: they are an unreachable private remote, not a hang, and the canary already skips.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: a new requirement for reaping pool-user processes when a loop unit stops.
- `platform`: a new requirement for the deadline on the fetching steps of `mix lagrange.upgrade`.

## Impact

- lagrange_loop: `Lagrange.Loop.Watch` (the unit it starts), `Lagrange.Loop.Agent.Cli` (the tag a turn carries), one new module for the reap, one `mix lagrange.loop` subcommand.
- lagrange_gen: `Mix.Tasks.Lagrange.Upgrade` (`step/4` and its shell).
- lagrange_host: a test that the sudoers rule and `lagrange-as` stay as they are.
