## Context

Two seat paths exist side by side. `GateSlot` (a `.exs` loaded before deps
compile) holds local slots and ships an argument-free precommit over SSH
(`GateSlot.Offload`). `Gatehouse.HeavyRun.Queue` with `Route` places heavy
runs among seats and already reads the seats files. A product's `prepush`
uses the first path, so it never leaves the workstation.

| Evidence | Where |
|---|---|
| only precommit offloads | `packages/gatehouse/priv/mix/gate_slot.exs:46` |
| offload reads `handback:` only | `gate_slot.exs:809-829` |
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
`packages/gatehouse/lib/mix/tasks/gatehouse.heavy.ex:153`), so the log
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
longer (open question 1).

### D2 - One seat list for offload, hand-back and router

`GateSlot.Offload.plan/1` and the hand-back take their host from
`Gatehouse.HeavyRun.Remote.seats/1` by `handback: [seat:]`, else by the
repository's name, else the `handback: [host:]` value. An address-shaped
`host:` (an IP literal or `user@` an IP) is reported once per run with the
`seats` row to write. Enforcement: `gates/FR-068/S1` to `S3` in
`packages/gatehouse/test/gatehouse/gate_slot_offload_test.exs`.

`GateSlot` is a `.exs` loaded before deps compile, so it cannot call
`Remote` at alias time; the alias resolves the seat when it runs, after
Mix has loaded the deps, as `plan/1` reads `.gatehouse.exs` today.

### D3 - The moduledoc says the product's path

`Code.require_file(Path.join(System.get_env("LAGRANGE_PATH") ||
"deps/lagrange", "packages/gatehouse/priv/mix/gate_slot.exs"), __DIR__)`.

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
