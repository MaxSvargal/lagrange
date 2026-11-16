## Context

See proposal.md, Why. `Gatehouse.GateSlot.hold/3` runs in the `mix`
process before dependencies compile. `take/4` walks the pool's ports and
binds the first free one. When all of them are held, it prints one
`waits, all N held` line, sleeps 500 ms (`@retry_ms`) and walks again.
There are three pools:

- light: 2 ports, 100 below the gate slots;
- gate: the whole pool of `count/3` ports;
- heavy: the same ports less the last one when the pool holds more than 1.

Slot records live in `$XDG_STATE_HOME/gatehouse/gate-<port>`.
`Gatehouse.HeavyRun.Arrival` on `lane/gate-fifo` (09db07b14) solves the
same problem for the heavy seats. It writes a ticket
`<os_time_us>-<os_pid>` in `gatehouse/arrivals-<heavy port>` and checks
liveness with `ps -o stat= -p PID`. A ticket is dropped by whoever meets
it dead, and a waiter falls back to unordered once, with a notice.

## Evidence

- Code reading at `server/main` (2026-11-16): the 500 ms retry with
  first-bind-wins is `take/4` in `packages/gatehouse/priv/mix/gate_slot.exs`.
  The script's moduledoc says that it loads before dependencies compile.
  Its only collaborator, `Gatehouse.GateSlot.Offload`, is defined in the
  same file.
- MEASURED 2026-11-14 (the Why of `admit-gate-waiters-in-arrival-order`):
  a local `mix precommit` waited about 2.5 hours while later runs passed
  it. That change's fix covers only `Gatehouse.HeavyRun.hold/3`.
- MEASURED 2026-11-16 (`size-local-gate-slots-by-measured-peak`, design,
  Evidence): the Mac's pool holds 1 slot, and a precommit waited about 14
  minutes with "all 1 held".

## Goals / Non-Goals

**Goals:** the oldest live slot waiter that can use a free port takes it;
a dead waiter blocks no one; ordering never fails a gate.

**Non-Goals:** one queue across the slot pool and the heavy seats; a
priority between gates; changing the slot count or the offload.

## Decisions

- **D1. Self-contained, Arrival's shape.** A ticket section of the script
  copies the shape of `Gatehouse.HeavyRun.Arrival`: `join`, `first?`,
  `leave`, `ps` liveness and one retry of the write when a concurrent
  `rmdir` takes the directory. It is copied, not called, because nothing
  compiled is loadable here. The section's moduledoc names Arrival, so a
  reader can keep the two in step. *Alternative:* load Arrival's source
  with `Code.require_file`. Rejected: it aliases `Gatehouse.HeavyRun` and
  `Records`, which are not compiled yet.
- **D2. One directory per port range, the kind on the ticket.** Gate and
  heavy waiters share ports, so they share
  `gatehouse/gate-arrivals-<first port>`. Light waiters use
  `gate-arrivals-light-<first light port>`. A ticket's contents are its
  kind and label. A waiter may bind port P when no older live ticket's
  kind includes P (S3). That keeps strict order on every port while a
  heavy waiter never blocks the gate-only port. *Alternative:* strict
  order across kinds. Rejected: a heavy waiter would block a gate run
  from a port the heavy run cannot use.
- **D3. Ticket only after the first failed walk.** A run that binds on its
  first walk takes no ticket, so a free machine pays nothing. A run that
  arrives while waiters exist reads the directory before its first walk.
  If any live older ticket could use a free port, it takes a ticket
  instead of binding. A new arrival therefore never passes the line in
  the 500 ms between two retries.
- **D4. Leave on every exit path.** The ticket is removed in the `after`
  of the wait, on a bind, on an offload run (`offered/2`), on `:unbound`,
  and in the SIGTERM handler that `lane/handback-hang` adds. A death that skips `after` leaves a dead
  ticket, which the next reader drops.
- **D5. Enforcement.** `testing/FR-1317/S1` to `S5` in
  `gate_slot_test.exs` start real OS processes that load the script, as
  that file's pool tests do, with a temporary `XDG_STATE_HOME` and
  `GATEHOUSE_HEAVY_PORT` set to a free range.

## Reuse record

- `Gatehouse.HeavyRun.Arrival` (`testing/FR-1277`): its shape is adopted
  by copy, for the reason in D1.
- `Gatehouse.GateSlot` records and `record_path/1`: adopted. The ticket
  directory sits beside them under the same state root.
- `Gatehouse.HeavyRun.Queue` tickets (`testing/FR-1239`): not adopted.
  They belong to the queue runner's admissions and need compiled modules.
- `Gatehouse.GateSlot.Offload`: unchanged. A run that offloads leaves its
  ticket (D4).

## Risks / Trade-offs

- [Two copies of one rule drift] Each copy names the other in its
  moduledoc. `testing/FR-1277/S1` and `testing/FR-1317/S1` assert the
  same order from the outside.
- [A reused pid makes a dead ticket look alive] The ticket's time is
  older than the process's start. The same risk is accepted in Arrival,
  and a reused pid of a short process ends soon after.
- [`ps` on every walk] One `ps` per older ticket, every 500 ms, while
  waiting. With the short lines of a 1 to 3 slot pool this is negligible.

## Migration Plan

None. With no ticket directory, the first waiter creates it. Roll back by
reverting the script, after which leftover tickets are ignored.
