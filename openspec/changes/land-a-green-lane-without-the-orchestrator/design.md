## Context

The chain from a green lane to `main` has its queue, lander, intake and
mirror push approved and built on `land/train-1121L`
(`land-green-lanes-in-host-trains`), its red-entry return approved
(`coding-loop/FR-155/S4`) and its pin raise approved
(`raise-a-consumers-pin-after-a-green-platform-main`). What a person still
does is prove the train off the loaded host, run the host's install step
after `main` moves, and read how long it took. The remote seat path exists:
`Gatehouse.HeavyRun.Remote.start/4` bundles a clean head over the base the
seat's mirror holds, runs `lagrange-lane-gate REPO prepush` attached and
returns `{:ran, status}` or `{:refused, reason}`; the loop host names each
check host as a remote seat in `/etc/lagrange/heavy-seats.exs`
(`deployment/FR-455`).

## Goals / Non-Goals

**Goals:** a queued lane is proven on the check host with no person, a
busy seat delays it and never returns it, the host's install step follows
each new `main`, and the lead time is printed.

**Non-Goals:** routing by expected finish, batching, the intake, the pin
raise, any push but to the host's mirror.

## Decisions

- **D1. The proof is a seat loop in `Land.Steps`.** `run_step(:prepush,
  entry, lane)` reads `land: [proof:]` of the lane's `.gatehouse.exs`. For
  `:remote` it calls `Remote.start(seat, lane, "prepush")` for each seat of
  `Remote.seats(lane)` in order. `{:ran, 0}` is green. `{:refused, _}`,
  and `{:ran, s}` with `s` in 75 (the run ended unread), 129 (the host
  lost its client) or 255 (ssh lost the host), are environment: the next
  seat is asked, and after a round of refusals the step sleeps
  `proof_retry_s` and starts the next round. Any other `{:ran, s}` is red,
  `{:error, "prepush on SEAT (HOST) exited S"}`. The seats, the start and
  the pause come from `Gatehouse.Config.override(:land_proof)` in a test.
  *Alternative:* enqueue the proof as a heavy-queue ticket and let the
  router of `testing/FR-1347` place it. Rejected for now: the router
  admits the local seat on a tie or with no history, which is the loaded
  host this change moves off; a second step can switch to it once the
  check host has a duration history.
- **D2. Spent rounds are `waiting`, not `failed`.** The step returns
  `{:wait, finding}`; `Steps.gate/4` halts with `{:wait, step, finding}`;
  the lander logs outcome `waiting` and ends with `{:waiting, outcomes}`,
  the entry first in the queue. The watch's next lander start
  (`coding-loop/FR-598`) tries again. `mix gatehouse.land run` exits 75,
  the code `lagrange-lane-gate` uses for busy. A loop's own turn treats
  `:waiting` like a lander still at work and polls again.
- **D3. Lead time from the first queue entry.** `Store.put/2` already
  keeps `queued` when a new head replaces an entry; `outcome/3` copies it
  and adds `lead_s` for `landed`. The status line reads the last 20
  landed outcomes of the log; the median is the lower middle value, the
  p90 the value at rank `ceil(0.9 * N)`.
- **D4. The watch keeps the last head in the common git directory.**
  `Lagrange.Loop.AfterLanding.run(root, config, commit)` compares `commit`
  with `lagrange/after-landing` under the common git directory, runs each
  command with `System.cmd` in `root` (stderr folded in, a 600 s bound by a
  task), records the events and writes the head. Failures go to
  `Lagrange.Loop.Inbox.open/2`, keyed by the command, so a command that
  keeps failing keeps one item. It runs after `Land.follow/3` in
  `Lagrange.Loop.Watch.tick/2`, so the head is the one the tick read.
- **D5. A local push URL is the host's mirror.** `Lagrange.Loop.Land`
  reads `git remote get-url --push origin` before `follow/3`; an absolute
  path or a `file://` URL passes, anything else returns `{:error, :push,
  url}` before any fetch or push. The train's push of `coding-loop/FR-599`
  calls the same check once it is on the base (task 4.2).

## Risks / Trade-offs

- [The check host is unreachable for hours] -> the entry waits, the land
  log says why, and `land: [proof: :local]` restores the local proof.
- [A lane whose suite hangs on the check host] -> the seat's wall time
  (`deployment/FR-448`) ends it with 124, a red step.
- [An after-landing command that is slow] -> the 600 s bound ends it as a
  failure with an item; the tick goes on.
- [A product that pushes to a remote mirror on purpose] -> it sets
  `push:` off, or runs its loop on the mirror's host, where the mirror is
  a path.

## Migration Plan

No data change. The defaults keep today's behaviour: `proof: :local`, no
`after_landing:`. Lagrange's `.gatehouse.exs` gains both settings by a
person step (task 5.1). Rollback: revert the settings.

## Open Questions

None. Assumed: 5 rounds of 60 s, then `waiting`; the lander takes remote
seats in their declared order.

## Reuse record

- `Gatehouse.HeavyRun.Remote.seats/1` and `start/4` for the proof.
- `Gatehouse.OpenSpec.Land.Store` and its kept `queued` for the lead time.
- `Lagrange.Loop.Inbox.open/2` and `Lagrange.Loop.Store.Event` for the
  after-landing record.
- Considered and not used: the heavy queue's router (D1), `prepare:` of
  `Lagrange.Loop.Config`, which runs in a slot, not in the checkout.

## Forward review

### Related changes

- `land-green-lanes-in-host-trains`: required; its lander start and
  intake feed the entries this change proves.
- `land-every-lane-through-one-queue`: `coding-loop/FR-155/S4` returns the
  red entry this change's red proof produces.
- `prove-landings-in-measured-batches`: its batch proof will call the same
  step.
- `raise-a-consumers-pin-after-a-green-platform-main`: the last link,
  unchanged.

### Options

Two-way doors: two settings and one outcome kind.

### Load and time budget

The proof moves a whole prepush off the loop host; the after-landing
commands run once per new `main`.

### Complexity

Linear in the seats times the rounds per entry.

### Resource bounds

One proof at a time per lander; the check host's seats bound its side.

### Recursion and re-entry

The lander lock keeps one lander; a `waiting` run ends and is restarted
by the watch.

### Failure and degraded mode

A busy or lost seat waits; a red gate is the lane's; a failed command is
an item.

### Security and tenancy

No new credential. The push guard narrows where a landing may push.

### Public interface

`land: [proof:, proof_attempts:, proof_retry_s:]`, `loop: [after_landing:]`,
the `waiting` outcome, exit 75 of `mix gatehouse.land run`, the `lead:`
status line, the `after_landing` event.

### Observability

The land log's `waiting` and `lead_s`, the status line, the
`after_landing` events and items.

### Second and third step

Route the proof through the heavy-queue router once the check host has a
history; add `land_lead_minutes` to `mix gatehouse.vitals`.

### Grounding

`packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex:19-28,90-100`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:113-260`,
`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:302-352`,
`packages/lagrange_loop/lib/lagrange/loop/land.ex:125-182`,
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:72-90`.
