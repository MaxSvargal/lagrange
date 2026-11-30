## Context

The route existed for the loop's precommit (`coding-loop/FR-723`), its staging and landing prepush (`coding-loop/FR-729`),
the heavy queue (`testing/FR-1347`), focused tests (`coding-loop/FR-1660`) and a lane's `mix precommit`
(`testing/FR-1247`). Each weighed finish times or the local load. The owner's rule of 2026-11-29 asks for one rule:
the gate host while it has room, the loop host for the rest.

## Evidence

- MEASURED 2026-11-29 05:47Z (orchestrator): 130.17.17.61 at load 80 on 16 cores; 178.172.172.255 with idle bursts.
- The finish-time pick: `lagrange@110643c55:packages/gatehouse/lib/gatehouse/heavy_run/route.ex:58`.
- The load and wait triggers of the offload: `lagrange@110643c55:packages/gatehouse/priv/mix/gate_slot.exs:974`.
- The edit hook entry: `lagrange@110643c55:packages/gatehouse_openspec/priv/claude_plugin/hooks/hooks.json:47`.

## Decisions

### D1. Room, not finish time

A remote seat has room when its load is under its ceiling (or unknown) and, for a heavy kind, it holds fewer runs than
it has heavy seats. A light `mix precommit` waits on no heavy run (`testing/FR-935`), so held heavy runs leave it room.
Among seats with room the most free cores win. No seat with room, or none answering, is the overflow: local, the line
ending `(overflow: no seat has room)`. The estimates stay on the line, so a person still sees what the run would take.
The loop route's own fallback over the local ceiling goes: the rule already covers it.

### D2. A refusal is an overflow; a lost seat is asked once more

A seat that refuses at start (busy, below the floor) already sends the run here: that is the overflow, unchanged. A
started run whose connection drops (exit 255) asks the same seat once more; a second loss runs here. The heavy queue
marks such a ticket so the router does not send it out again.

### D3. `mix precommit` offloads first, always

`Gatehouse.GateSlot.Offload` moves the run before it takes a local slot, with no load or wait trigger; the wait offer
goes. The alias offloads with no arguments or with only `--json`, and the commit hook's gate worker runs
`mix precommit --json`, so the hook follows the same path.

### D4. No test per edit

A per-edit run on the gate host costs a bundle, a seat and a compile there: minutes for a hook that should take
seconds, and it competes with real gates for seats. So the edit hook runs nothing: its `hooks.json` entry goes, and the
task gate runs the tests. `scoped-tests.sh` stays, unregistered, because `verification/FR-1051` (archived) specifies
and tests its stamp handling; removing the file is a separate change.

### D5. On a loop host with `lagrange-mix`, the shim alone places a check

Main took `build-and-test-only-on-the-check-host`: on a loop host with a check host, `lagrange-mix` is `mix` and sends
every mix command to a seat, running it here only when every seat is busy or none answers (`coding-loop/FR-1919`,
`deployment/FR-1676`). That is this rule at the level of every mix command, compile included. Two mechanisms on one
host would place one check twice: the loop VM routed a precommit to a seat with `mix gatehouse.remote`, whose own mix
the shim sent to a seat again. So every run the shim starts here (a fallback, the loop VM) carries
`GATEHOUSE_LOCAL_ONLY=1`: the routes of this change see no seat and run "here", which is the shim again. The routes
keep this rule for a host with seats and no shim; the shim keeps its rule, with its wait while the loop host is at
its cores (the owner, 2026-11-29, translated: "and even then without overloading 130").

## Risks / Trade-offs

- **A slow seat with room is chosen over a fast idle local seat.** That is the owner's rule; the route line keeps both
  estimates, so the cost is measurable.
- **A coder sees no test result after an edit.** `mix lagrange.focus` is the way, on the gate host first.
- **A product without a `precommit` alias**: the gate worker now runs `mix precommit --json`, which such a product
  must define.
