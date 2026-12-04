## Context

Three gaps on the dev server loop host went unseen for days on
2026-11-19:

- `Lagrange.Loop.Slot.wait/3` recurses with the `pool` map it was given
  (`packages/lagrange_loop/lib/lagrange/loop/slot.ex`), and the runner
  builds that map once from `HostProfile.pool/1` at loop start
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:231`). A `slots:` raised by a converge reaches only loops
  that start after it. `Worktree.slotted/5` passes no `:waiting`
  callback from the runner, so a waiting loop records no event and the
  stall item of `coding-loop/FR-272` does not fire, because the loop is
  live.
- The steward unit (`roles/loop_host/templates/lagrange-steward.service.j2`)
  runs `ExecCondition=/bin/sh -lc 'exec mix lagrange.loop steward
  --check'`. systemd skips the unit without a failure on any exit from 1
  to 254, so a held repository (exit 1 by `coding-loop/FR-517`), a
  compile error and a missing `mix` all look the same: a skip. The
  checkout task (`tasks/steward_checkout.yml`) prints a `debug` line when
  the mirror lacks the branch and accepts a failed fetch. No pass is
  recorded anywhere a watch reads.
- `tasks/main.yml` writes `/etc/lagrange/host-converged` with the fixed
  content `loop_host\n`. Ansible leaves an equal file alone, so the
  file's time is the first converge, and nothing names the commit.

## Goals / Non-Goals

**Goals:**
- A raised pool size reaches a loop already waiting, at its next try.
- Each silence (a long slot wait, a steward without passes, a host
  behind its source) opens one item addressed to the orchestrator, the
  way `coding-loop/FR-272` opens a stall item.
- An enabled steward that cannot have a checkout fails the converge.

**Non-Goals:**
- Converging the host automatically. The steward's converge action of
  `coding-loop/FR-365` stays the path; it is not implemented yet, and
  this change gives it the marker to compare against.
- Changing the machine limit or how slots are shared between
  repositories (row 3 of the proposal: approved changes cover it).
- Fixing the crash classes of RESHER loops 195, 194 and 15 (row 4).

## Decisions

### D1: the wait takes a reader, not a size

`Slot.wait/3` gains the option `:pool_now`, a zero-arity function that
returns the current pool or `{:error, reason}`. Each try calls it first;
on an error the wait keeps the last pool and writes the warning once.
The runner passes `fn -> HostProfile.load(root) |> pool end`. `take/2`
already walks `1..pool.size`, so a lowered size takes nothing above it
and leaves held slots alone: a slot is held by its lock file, which the
wait never removes.

Alternative: re-read in `take/2`. Rejected: `take/2` has callers that are
not waits (the warm-slot refill), which should keep a fixed pool for one
call.

### D2: the slot wait is a recorded event, the item sums per change

The runner passes `:waiting` to `Worktree.create/5`, which already
forwards it to `Slot.wait/3`; it records `slot_waiting` with the pool's
directory, size and holders. `slot_taken` is recorded on return with the
waited milliseconds. The watch sums waits per change since the change's
last task commit, so a wait that a deadline ends and a new loop restarts
still adds up. Free-the-slots (`lane/free-parked-slots`) proposes a
deadline on a slot wait; summing keeps this item useful whichever lands
first.

### D3: the steward is judged by its passes

`Lagrange.Loop.Steward.pass/1` records `steward_pass` at its end through
`Lagrange.Loop.Store.Event` (`kind`, `repo_root`, `data`), shadow passes
too, held passes too. The watch reads the newest such event; it does not
read the unit's result to decide, only to describe. This makes every
skip count as no pass without telling holds from crashes in the unit:
the watch reads the hold itself (`Lagrange.Loop.Steward.Pause.held/1`).

Alternative: make `ExecCondition` exit 255 on anything but a hold, so
the unit fails. Rejected as the only fix: a compile error in `mix`
itself exits 1 before the check runs, and a failed unit still alarms
nobody unless a watch reads it.

### D4: the watch knows the steward from its profile

Only one account's database receives steward passes (`steward.env.j2`
sets `LAGRANGE_LOOP_DATABASE_URL={{ lagrange_steward_database }}`). The
converge writes `steward: [every_minutes: N]` into that account's host
profile only (`deployment/FR-441`), so exactly one watch opens the item.
`HostProfile` gains the `steward` key.

### D5: the marker carries the commit

`LagrangeHost` passes the converging checkout's `git rev-parse HEAD`, a
dirty flag, and the source (`lagrange_source_repo`, `lagrange_source_ref`,
by default the item 6 mirror `/srv/git/lagrange.git` and `main`) as extra
variables. The role writes them with `at:` from `ansible_date_time`.
`LagrangeHost.Config.converged_marker/0` and `LocalPlay` read presence
only, unchanged. The watch reads the marker, runs
`git -C SOURCE rev-list --count MARKER..REF` and
`git -C SOURCE log --format=%ct MARKER..REF` for the oldest missing
commit, and `git diff --name-only` for the roles.

### D6: thresholds sit in the health keyword

`Lagrange.Loop.Config`'s `@health` list gains `slot_wait_minutes: 30`,
`steward_silent_minutes: nil` and `converge_hours: 24`. For
`steward_silent_minutes`, `nil`, given by the operator or left as the
default, means six times the profile's period; the item is off only
while the profile names no steward. For the other two, `nil` given by
the operator turns the item off, the same as `stall_minutes: nil`.

## Risks / Trade-offs

- [A source repository the watch's account cannot read] → one warning
  per change of the error, and no item; `status` shows the warning.
- [A slot wait item while a person deliberately lowered the pool] → the
  item names the size and holders, so the orchestrator sees why; it
  closes when a slot is taken.
- [Clock skew between the operator machine and the host] → the marker's
  `at:` comes from the host's own clock, and the lag counts from commit
  times in the source, so skew shifts the item by the skew only.

## Migration Plan

No database migration: new `kind` values of `Lagrange.Loop.Store.Event`.
A marker in the old form counts from its file time until the first
converge after the deploy rewrites it. Rollback: revert the commits; the
old code ignores the new marker lines and the `steward:` profile key.

## Open Questions

- Fold `coding-loop/FR-589` and `FR-590` into
  `free-the-slots-parked-loops-hold` instead? Recommended: no, keep them
  here; that draft frees slots, this one sees the wait, and both can land
  in either order.
- Should a `host_behind` item ask the steward to converge once its
  converge action exists? Recommended: yes, in the change that
  implements that action, not here.

### Reuse record

- `coding-loop/FR-272` stall item (`Lagrange.Loop.Watch`): the open-once,
  `on_wait`-once, close-on-clear shape is reused for all three items.
- `coding-loop/FR-273` journal tail: reused for the steward item's tail.
- `Lagrange.Loop.Steward.Pause.held/1` and the hold of `coding-loop/FR-516`:
  reused as the steward's hold.
- `HostProfile.load/2` and `HostProfile.pool/1`: reused as the reader of
  D1.
- `Lagrange.Loop.Store.Event` `:record`: reused for the three new event
  kinds.
- `size-the-warm-slot-pool-from-the-host` (approved, `lane/lessons-1119`)
  sets the size this wait now re-reads; not duplicated.
- The steward's converge action (`Lagrange.Loop.Steward.HostActions`):
  checked; not implemented, so not adopted as the gap 7 fix.

## Forward review

### Related changes

- `size-the-warm-slot-pool-from-the-host` (approved): sizes the pool;
  this change makes waits follow it.
- `free-the-slots-parked-loops-hold` (draft): frees slots; the summed
  wait of D2 survives its deadline.
- `steward-the-loop-host-by-a-written-policy` and
  `run-one-steward-pass-in-shadow` (approved): the passes recorded here.
- `restart-a-loop-that-crashed-on-the-platform` and
  `give-every-failed-loop-a-retry-or-a-question` (approved): reach the
  host through the converge `host_behind` asks for.

### Options

Re-read in the wait (chosen) or restart waiting loops on a converge
(heavier, loses the loop's state). Judge the steward by events (chosen)
or by unit results (misses skips). Converge automatically after `main`
moves (needs the steward's converge action and its policy) or alarm
(chosen).

### Load and time budget

One profile read per slot try (every `@every_ms`, a small file). Per
watch tick: one event query per item kind and, for `host_behind`, three
`git` reads of a local bare repository, each under 100 ms on the dev
server's mirror size; not yet measured, task 4.1 measures it.

### Complexity

Linear in the waiting loops and in the commits between marker and
source; `git` does the walk.

### Resource bounds

One open item per change for `slot_wait`, one per host for
`steward_silent` and `host_behind`. Events: two per slot wait, one per
steward pass (288 a day at 5 minutes).

### Recursion and re-entry

`Slot.wait/3` keeps its tail recursion; the reader does not recurse. The
watch's items do not trigger watch ticks.

### Failure and degraded mode

An unreadable profile keeps the last size; an unreadable source opens no
item and warns; an unreadable journal reads `unavailable`. None of them
stops the watch.

### Security and tenancy

The watch reads the marker (world-readable, 0644) and the mirror through
its own account. No secret is read or written. No tenant data.

### Public interface

New event kinds `slot_waiting`, `slot_taken`, `steward_pass`; item kinds
`slot_wait`, `steward_silent`, `host_behind`; health keys
`slot_wait_minutes`, `steward_silent_minutes`, `converge_hours`; profile
key `steward`; marker lines `commit:`, `source:`, `at:`, `dirty:`.

### Observability

Each item names what it measured. `mix lagrange.loop status` lists open
items as it does today.

### Second and third step

Second: the steward's converge action closes `host_behind` itself.
Third: the `slot_wait` item suggests the size the host profile allows.

### Grounding

Read on `origin/main` at `b335cd8f8`: `slot.ex`, `worktree.ex:68`,
`packages/lagrange_loop/lib/lagrange/loop/runner.ex:222-237`, `host_profile.ex:290`, `inbox.ex:351`,
`packages/lagrange_loop/lib/lagrange/loop/tasks.ex:61`, `steward.ex:40-110`, `packages/lagrange_loop/lib/lagrange/loop/config.ex:104`,
`roles/loop_host/tasks/main.yml:116-122`, `tasks/steward_checkout.yml`,
`templates/lagrange-steward.service.j2`, `templates/host_profile.exs.j2`.
