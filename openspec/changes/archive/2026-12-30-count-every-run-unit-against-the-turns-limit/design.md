## Context

See proposal.md, "Why", for the figures. This section reads them against
the code on `server/main` at `e7c093471`.

## Evidence

MEASURED 2026-11-18 on the dev1 loop host (16 cores): load average 47, 39
BEAM VMs, 9 counted loop units, 5 `lagrange-loop-resume-*` units, 3
`lagrange-loop-rerun-*` units and an answer worker, none of them counted;
gate runs red under that load. What the code says:

1. **The count.** `in_flight/2` of `Lagrange.Loop.Watch`
   (`loop/watch.ex:510-532`) runs `systemctl --user list-units --plain
   --no-legend --state=active,activating,deactivating,reloading
   lagrange-loop-*` and keeps a line only when it matches
   `^(lagrange-loop-[0-9a-f]{8})\.service\s`. A unit named
   `lagrange-loop-resume-ab12cd34` matches the glob and fails the regex.
   The regex exists to leave out the watch's own unit, which
   `Lagrange.Loop.ServiceUnit.name/1` names `lagrange-loop-<checkout>`.
2. **The room.** `room/1` (`loop/watch.ex:505-506`) is the limit minus
   `in_flight`, and the start loop of `decide/2` stops at
   `length(starts) >= room`.
3. **Runs outside the watch.** `mix lagrange.loop answer` calls
   `Runner.answer/4` in the caller's process, and the default effect of
   `Lagrange.Loop.Decide` for a run does the same (`decide.ex:281-282, `default_effect/4``).
   An answered run's loop already has an outcome, so it is not a live loop
   either. Units started by hand with `systemd-run` take whatever name and
   slice the person gives.
4. **Gate scopes.** Staging runs its gate as `lagrange-gate-<head>-<time>`
   in `lagrange-runs.slice` (`staging.ex:341`, `Gate.scoped/3`); it is
   outside any loop unit and not counted.

## Existing requirements this change extends

- `coding-loop/FR-321` (the turn limit counts the whole host): FR-552
  says which units make up "every loop run unit".
- `coding-loop/FR-522` (repositories share one loop database's limit):
  unchanged; FR-552 changes the count each share is taken from.
- `coding-loop/FR-523` (the load bound): unchanged, a second hold.
- `deployment/FR-349` (the run slice): its name is the one FR-552 reads.
- `admit-every-gate-run-through-one-seat`, `gates/FR-056` to
  `gates/FR-060` (approved, 0 of 8 tasks): the gate-side cap. The seat
  admits gate runs by CPU and memory across products and worktrees; this
  change caps the units that hold a BEAM VM and run coder turns. A loop's
  own gate runs inside its loop unit and is one unit here; a staging gate
  scope is one unit here and one seat holder there. When the seat lands,
  the two bound different things and neither reads the other.

## Goals / Non-Goals

**Goals:** the watch never starts a loop past `turns` because of a unit
it did not name; a person who starts a run by hand gets a slot or a
clear wait.

**Non-Goals:** stopping running units; the gate seat; launchd hosts.

## Decisions

### D1 - read the slice, then the names

`Lagrange.Loop.Limits.in_flight/1` (moved from the watch, so the commands
read the same count) makes two reads of the user manager:

1. Every active service or scope unit whose `Slice` is
   `lagrange-runs.slice`: `systemctl --user list-units --plain
   --no-legend --state=active,activating,deactivating,reloading
   --type=service,scope`, then `systemctl --user show -p Id,Slice` on
   the listed units, in one call. Listing the slice's own dependencies
   does not name transient children, so the unit list with its `Slice`
   is the read.
2. Every active unit named `lagrange-loop-*` or `lagrange-gate-*` outside
   the slice, less the watch service units: a unit whose `ExecStart`
   holds `lagrange.loop watch` (`systemctl --user show -p ExecStart`).

The result is a set of unit names, so a unit seen by both reads counts
once (FR-552 S5). Its kind comes from the name as FR-552 states.

Alternative: widen the regex to `lagrange-loop-.+`. Rejected: it counts
another repository's watch unit, and misses a unit a person names
differently but runs in the slice.

### D2 - the wait line names the kinds

`Limits.limit_wait/2` takes the count by kind and prints `the machine's
limit of N loops at once: N of N in flight: 9 loop, 5 resume, 3 rerun, 1
answer`. It keeps the prefix `the machine's limit of ` that
`Limits.holders/1` matches, so FR-522's share reading is unchanged.

### D3 - hand-started runs run in a scope and queue

`mix lagrange.loop run` (without `--loop`, which the watch passes) and
`mix lagrange.loop answer` re-run themselves as `systemd-run --user
--scope --slice=lagrange-runs.slice --unit=lagrange-loop-<kind>-<id8>`
when the user manager answers and `LAGRANGE_LOOP_SCOPED` is unset, the
same wrapper `Gate.scoped/3` builds for gates; a scope keeps the
terminal, so the person sees the run as before. Before the first turn
the command reads `Limits.room/1`; at 0 it prints the D2 line with
`queued:` in front and reads again every `tick` seconds of the watch
config, never sleeping without a read. The oldest waiter goes first: a
waiter records a `run_queued` event, and a read with room starts only
the waiter whose event is oldest among those still waiting.
`--no-wait` exits 75 after the line.

`Lagrange.Loop.Decide`'s default run effect starts `mix lagrange.loop
answer RUN --decided` as a transient service unit in the slice (the way
`Watch.unit/4` starts a loop) instead of calling `Runner.answer/4` in the
deciding process, and revises the run's item to `queued` while that
command waits (`Inbox.revise/3`). Where the user manager does not answer,
the effect keeps today's in-process call.

Alternative: the watch starts queued answers on its tick. Rejected: it
adds a second start path to the watch for what the command can do
itself, and a person running `answer` in a terminal would lose its
output.

### Reuse record

- `Lagrange.Loop.Watch.in_flight/2`, `run_units/0`, `room/1`: moved into
  `Lagrange.Loop.Limits` and widened.
- `Lagrange.Loop.Limits.slice/0`, `limit/1`, `limit_wait/1`,
  `holders/1`: reused; `limit_wait` grows an argument.
- `Lagrange.Loop.Gate.scoped/3`: the scope wrapper, reused for D3.
- `Lagrange.Loop.Watch.unit/4`: the transient unit start, the model for
  the decided answer.
- `Lagrange.Loop.ServiceUnit.name/1`: names the watch unit; D1 reads
  `ExecStart` instead, so another repository's watch is also left out.
- `Lagrange.Loop.Inbox.revise/3`: the `queued` text.
- `Gatehouse.HeavyRun` queue and the seat of
  `admit-every-gate-run-through-one-seat`: considered for the queue of
  D3 and not adopted; they admit gate runs by port and capacity, not
  loop units by count, and the seat is not built.

### Enforcement

The scenarios in `contract.yaml`, with a scripted `systemctl` on `PATH`
as `limits_memory_test.exs` does, run by the `lagrange_loop` suite in
`prepush`.

## Risks / Trade-offs

- [A unit a person starts for something else under `lagrange-loop-`]
  -> it counts; the wait line names its kind, so the person sees why.
- [A stuck unit holds a slot] -> as today for loop units; the watch's
  orphan and OOM paths (`coding-loop/FR-322`) see it, and the wait line
  names it.
- [`systemctl show` per unit costs a call each] -> only `lagrange-*`
  units are shown, a few dozen at most, once per tick.
- [A queued answer waits behind many loops] -> the line says how many
  are in flight; `--no-wait` gives the person the choice.

## Migration Plan

No data migration. Units started before the upgrade count by D1 on the
first tick. Rollback is a revert.
