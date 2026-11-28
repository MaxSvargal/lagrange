## Context

The host has every piece of a train except the hand that starts it. The
queue and its lock are built (`Gatehouse.OpenSpec.Land`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:43-59`
and `:113-160`): `run/2` returns `{:busy, ...}` at once while a live lander
holds the lock and otherwise drains the queue. The batch proof on the
merge tree is approved (`coding-loop/FR-454`, `FR-456`). A loop on the
host lands its own entry as its owner (`Lagrange.Loop.Land.queued/5`,
`packages/lagrange_loop/lib/lagrange/loop/land.ex:80-86`), and with `push: true` sends the merge to the mirror's
`main` and `green` in one leased atomic push (`packages/lagrange_loop/lib/lagrange/loop/land.ex:175-182`). The
mirror forwards every head to the `forward:` URL (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:24-36`).
The watch ticks every `interval` seconds (`packages/lagrange_loop/lib/lagrange/loop/config.ex`, default 60) and
already runs side work per tick: the staging step, the pin, the reap.

## Goals / Non-Goals

**Goals:** a green lane lands with no person or model step; `main`
reaches the forward URL only on a commit whose exact tree a prepush
proved.

**Non-Goals:** the queue's order, batching and bisection (approved
elsewhere); new credentials; product repositories' remotes.

## Decisions

- **D1. The watch starts the lander, it does not run it.** Each tick reads
  `Gatehouse.OpenSpec.Land.status/1`; when the queue holds an entry with no
  live `owner` and the lock is free or stale, the watch starts
  `mix gatehouse.land run` in its own `systemd-run --user` unit, the way it
  starts a loop (`watch.ex`, the `:start` option), and records
  `lander_started` with the queue's length. The lock of `coding-loop/FR-155`
  keeps a second start harmless. *Alternative:* a steward `land` entry.
  Rejected: the steward acts on verdict rows that name branches and runs
  the ops-only `mix lagrange.land` (`packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex:108-117`); a queued
  entry has no row yet, and the queue is the one landing path
  (`coding-loop/FR-535`).
- **D2. A push to `train/NAME` on the mirror is the request to land.** The
  orchestrator's act shrinks to a push the owner already allows
  (standing permission 6, branches to the dev-server mirror). The watch
  fetches `refs/heads/train/*`, adds a worktree for each head not queued
  under the loop's worktree root, and enqueues it with `--change` from the
  `Change:` trailer of its newest commit, else the part of NAME after
  `train/`. A new head of the same branch replaces the entry in place
  (`coding-loop/FR-458`). After the entry's outcome is logged the watch
  deletes `train/NAME` on the mirror; a returned entry's step and finding
  open one inbox item keyed by the branch and head
  (`Lagrange.Loop.Inbox.open/2`). *Alternative:* an ssh call that runs
  `mix gatehouse.land enqueue` on the host. Rejected: it needs a login the
  lane does not hold, while the mirror push already exists.
- **D3. `green` follows a prepush only.** `Lagrange.Loop.Runner.land/3`
  passes `push: :main_and_green` only when `finish_gate` is `prepush`, and
  `push: :main` otherwise; `Land.publish/5` pushes the refspecs the mode
  names and, before the push, checks that the merge's tree is the graded
  head's tree (as `Gatehouse.OpenSpec.Land.Steps.merge/4` already does,
  `packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex:194-216`). With `push: :main`, `green` waits for the proof of
  `deployment/FR-258` or `FR-359`.
- **D4. The forward holds `main` until `green` holds it.** The hook reads
  `refs/heads/green` after the push; when it names the commit `main` names,
  the forward pushes `+refs/heads/*` as today; otherwise it pushes every
  head but `main` and logs `main held at SHA: green at G`. `lagrange-green`
  forwards after its `update-ref` of `green` by the same script, so a held
  `main` goes out once its proof passes. The forward stays in the
  background and exits 0 (`deployment/FR-303/S2`).

## Risks / Trade-offs

- [A lander started for an entry whose lane is gone] -> the lander already
  fails it with "no worktree" (`Gatehouse.OpenSpec.Land.Steps.ready/2`,
  `packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex:128-143`), and the watch's next tick
  sees an empty queue.
- [A `train/` push by mistake] -> it lands only through the same proof; a
  red batch returns it. The push itself is the request, so a person who
  wants no landing pushes under `lane/`.
- [GitHub lags the mirror between a landing and its proof] -> intended:
  that lag is the rule. With `finish_gate: prepush` the landing moves
  `green` itself and there is no lag.
- [Two watches on one host] -> each repository has one watch; the lander
  lock is per repository.

## Migration Plan

No data change. A repository without `land: [intake:]` gets no intake, and
`land: [auto: false]` restores the person's start. The forward's change
applies on the next converge; refs the mirror already forwarded stay.
Rollback: revert; the queue's entries stay valid for a manual
`mix gatehouse.land run`.

## Open Questions

None. Assumed: the intake prefix is `train/` (one name, set in `land:`),
and the steward's `land` verb stays for rows that name branches.

## Reuse record

- `Gatehouse.OpenSpec.Land` (`enqueue/3`, `run/2`, `status/1`, `Lock`) for
  the queue and the lander; `Land.Steps.merge/4`'s tree check.
- `Lagrange.Loop.Land.publish/5` and its leases for the push.
- The watch's unit start (`Lagrange.Loop.Watch`, the `:start` option) and
  `Lagrange.Loop.Inbox.open/2` for a returned entry.
- `templates/post-receive.j2` and `files/lagrange-green` of the
  `loop_host` role.
- Considered and not used: the steward's `land` verb and `mix lagrange.land
  --batch` (see D1); `Gatehouse.OpenSpec.LaneNew` for the intake worktree,
  which cuts a new branch rather than checking out a fetched one.

## Forward review

### Related changes

- `land-every-lane-through-one-queue`, `prove-landings-in-measured-batches`:
  required; this change starts and feeds their lander.
- `keep-coding-while-the-train-proves`: its `queued` loops are the entries
  D1 starts the lander for.
- `stabilize-the-loop-and-main-gate`: `deployment/FR-303` is the forward
  D4 narrows.
- `steward-the-loop-host-by-a-written-policy`: unchanged; its `land` verb
  stays for verdict rows that name branches.

### Options

Two-way doors: a config switch, a branch prefix, one hook condition.

### Load and time budget

One `status` read and at most one `git fetch` of `train/*` per tick; the
proof is the queue's own heavy run, not added work.

### Complexity

Linear in the queue's length and the `train/` heads per tick.

### Resource bounds

One lander unit per repository; one worktree per queued `train/` head,
pruned after landing (`testing/FR-1340`).

### Recursion and re-entry

The lander lock makes a second start return at once.

### Failure and degraded mode

A failed unit start is recorded and retried next tick; a failed forward is
logged and retried by the next push or proof.

### Security and tenancy

No new credential; the mirror push is already granted; the forward key is
the person's.

### Public interface

The `train/` branch prefix, `land: [auto:, intake:]`, the
`lander_started` event, the forward log's `main held` line.

### Observability

`lander_started` events, the land log, the forward log, `metrics` minutes
from intake to landing.

### Second and third step

A `train/` push could carry its own priority (`coding-loop/FR-459`); the
steward's `land` verb could then enqueue instead of landing.

### Grounding

`packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:39-160`,
`packages/lagrange_loop/lib/lagrange/loop/land.ex:52-58,146-153`,
`packages/lagrange_loop/lib/lagrange/loop/runner.ex:799-809`,
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:72-100`,
`packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2`,
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green:72-78`.
