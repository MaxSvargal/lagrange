## Context

Two seat paths exist side by side. `GateSlot` (a `.exs` loaded before deps
compile) holds local slots and ships an argument-free precommit over SSH
(`GateSlot.Offload`). `Gatehouse.HeavyRun.Queue` with `Route` places heavy
runs among seats and already reads the seats files. A product's `prepush`
uses the first path, so it never leaves the workstation.

| Evidence | Where |
|---|---|
| only precommit offloads | `packages/gatehouse/priv/mix/gate_slot.exs:46` |
| offload reads `handback:` only | `gate_slot.exs:815-835` |
| router reads the seats files | `gatehouse/lib/gatehouse/heavy_run/remote.ex:1-14` |
| address committed | Axonn `axonn@3c750c545:.gatehouse.exs:6-10` |
| wrong moduledoc path | `gate_slot.exs:6` |

## Goals / Non-Goals

Goal: a product's heavy gate never runs a workstation out of memory while a
seat is free, and a product repository holds no host address. Non-goals are
in the proposal.

## Decisions

### D1 - The heavy alias enqueues and follows

For `heavy: true` and no extra arguments, `alias/2` runs
`mix gatehouse.heavy enqueue -- mix <task>` and then follows the ticket as
`mix gatehouse.heavy wait ID` does (`follow: true`,
`packages/gatehouse/lib/mix/tasks/gatehouse.heavy.ex:160`), so the log
streams and the exit status is the run's. A run placed locally takes the
local heavy seat as today. Inside a held run, or with arguments, the alias
keeps today's local path. Enforcement:
`packages/gatehouse/test/gatehouse/gate_slot_heavy_route_test.exs`
(`gates/FR-069/S1` to `S4`).

Placement is the router's (`testing/FR-1347`, `FR-1348`): over the local
ceiling the local seat is passed over; with the local heavy slots held, the
seat with the earlier expected finish wins, which keeps a 13-minute Mac run
off a host whose measured run is 111 minutes unless the Mac is overloaded.

Rejected: a second SSH transport for prepush beside `GateSlot.Offload`,
which `admit-every-gate-run-through-one-seat` D5 says to delete; moving on
"held" alone regardless of finish time, which can make the person wait
longer (D4).

### D2 - One seat list for offload, hand-back and router

`GateSlot.Offload.plan/1` and the hand-back take their host from
`Gatehouse.HeavyRun.Remote.seats/1` by `handback: [seat:]`, else by the
repository's name, else the `handback: [host:]` value. An address-shaped
`host:` (an IP literal or `user@` an IP) is reported once per run with the
`seats` row to write. Enforcement: `gates/FR-068/S1` to `S3` in
`packages/gatehouse/test/gatehouse/gate_slot_offload_test.exs`.

This is how the loop host's address committed in Axonn's `.gatehouse.exs`
(`axonn@3c750c545:.gatehouse.exs:6-10`) goes away: task 4.2 replaces it
with `handback: [seat: "loop"]`, and the seats file outside the repository
holds the address.

`GateSlot` is a `.exs` loaded before deps compile, so it cannot call
`Remote` at alias time; the alias resolves the seat when it runs, after
Mix has loaded the deps, as `plan/1` reads `.gatehouse.exs` today.

### D3 - The moduledoc says the product's path

`Code.require_file(Path.join(System.get_env("LAGRANGE_PATH") ||
"deps/lagrange", "packages/gatehouse/priv/mix/gate_slot.exs"), __DIR__)`.

### D4 - The router places a held heavy prepush by finish time

2026-11-21, decided by the orchestrator. With the local heavy slots held,
the router picks the seat with the earlier expected finish, the local seat
included; "held" alone never moves a run. The person gets the result
soonest. Enforcement: `gates/FR-069/S2`.

### D5 - The overload rerun streams bytes

2026-11-21, decided by the orchestrator. `Gatehouse.Gates.rerun_in/2`
(`packages/gatehouse/lib/gatehouse/gates.ex:1781-1785`) streams the rerun's
output through `IO.stream(:stdio, :line)`, a unicode device, so a chunk
that is not whole UTF-8 (a split multi-byte character or a binary byte)
raises `ArgumentError` in `put_chars`, and the writer then dies with
`:epipe`. It streams through `IO.binstream(:stdio, :line)` instead, which
writes the bytes as they come. A gate's output is shown, never refused.
Enforcement: the `testing/FR-1349` test in
`packages/gatehouse/test/gatehouse/gates_test.exs` (task 1.2).

### D6 - Seat lookup in `GateSlot.Offload` reads the seats files itself

2026-11-21, decided by the lane. `GateSlot` runs before the dependencies
compile, and its purpose is that nothing compiles before a slot is taken;
calling `Gatehouse.HeavyRun.Remote.seats/1` from `plan/1` would compile the
product's dependencies first. `Offload.plan/1` therefore reads the same
inputs with the same rules in the `.exs` (`.gatehouse.exs` `heavy: [seats:]`
and `handback:`, then `GATEHOUSE_HEAVY_SEATS`, `/etc/lagrange/heavy-seats.exs`
or `$XDG_CONFIG_HOME/lagrange/heavy-seats.exs`, rows keyed by the checkout's
name). The hand-back, a compiled module, calls `Remote.seats/1`. Order in
`plan/1`: `seat:`, then the seat whose `repo:` is the `handback:`'s `repo:`,
then `host:`; an own `host:` seat has the same host, so the order shows only
with a seats-file row for the repository. The one-time report is printed by
`plan/1`, which the alias calls once per run.

### D7 - The hand-back keeps `path:`

2026-11-21, decided by the lane. A seat row holds a host, not the checkout
path the hand-back's pass import reads. `handback: [seat:, path:]` takes the
host from the seat and the path from `.gatehouse.exs`; a missing `path:`
reports the error it reported for a `host:` with no `path:`.

### D8 - What the alias enqueues, and the S3 load

2026-11-21, decided by the lane. `alias/2` enqueues `mix GATE` (for
`gatehouse.run prepush`, `mix prepush`), because the router's gate kind is
`prepush` only for `mix prepush` (`Gatehouse.HeavyRun.Seat.kind/1`); the
queued run enters the alias again and takes the local path, being inside a
held run. `GATEHOUSE_LOCAL_ONLY=1` keeps the old local slot path, as the
escape hatch says. The enqueue runs `mix gatehouse.heavy` through
`Mix.Task.run`, which loads the project first: one compile on the
workstation before admission, cached for the run that follows. Test
`gates/FR-069/S3` leaves the workstation under its ceiling: over the
ceiling with no seat answering, the queue's admission waits for the load
(`testing/FR-1348`) instead of starting the run, which the router, not
this change, decides.

## Reuse record

| Need | Reused | Why not new |
|---|---|---|
| placement among seats | `Gatehouse.HeavyRun.Route` | shipped |
| seat list | `Gatehouse.HeavyRun.Remote.seats/1`, seats files | shipped |
| streaming a run | `mix gatehouse.heavy wait` follow | shipped |
| remote prepush | `lagrange-lane-gate REPO prepush` (`deployment/FR-422`) | shipped |
| new code | the alias branch, the seat lookup in `plan/1`, one report | nothing joins the alias to the queue |

## Risks / Trade-offs

- [A remote prepush records its pass on the host, not the workstation] ->
  `import-a-pass-from-its-seat-and-find-the-agent-cli` already imports a
  seat's pass; S3 asserts `mix gatehouse.passed prepush` sees it.
- [The seats file is missing on a fresh workstation] -> the run stays
  local, as with no `handback:` today.

## Migration Plan

1. Ship D1 to D3.
2. The owner adds the loop host to the workstation's seats file; Axonn
   deletes `handback: [host:, remote:]`.
3. `admit-every-gate-run-through-one-seat` later replaces `GateSlot` and
   keeps both behaviours under `gates/FR-059` and `gates/FR-060`.
