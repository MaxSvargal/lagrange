## Context

See proposal.md, Why and Evidence. The fallback host's own admission (`coding-loop/FR-1919`, refused at 80% CPU busy with steal) and quota (`testing/FR-9162`, 85%) exist; the loop's route never asks it and counts remote gates as local load.

## Decisions

- D1. The fallback mark lives on the fleet's check row, the estate's one declaration of check hosts, and flows into the derived seats file and check hosts; the role's hand-written `heavy-seats.exs.j2` takes the same `fallback` key for a host without a fleet.
- D2. The route keeps its rule (`testing/FR-1616`) among primary seats and takes a fallback seat only when none has room. A refusal (every seat held, exit 75) does not show in a report, so the loop sends a refused gate once to the fallback seat before running it here.
- D3. Admission stays on the fallback host: the claim carries `--fallback`, which its entry refuses at its CPU ceiling and runs under its quota. A refusal there runs the gate here as today.
- D4. A loop's phase `remote` is recorded by the runner through a `:placed` callback of `Gate.check/4`, set only in the task check (`check_turn`), so no other caller's phase changes. The count is one `Ash.count!` over the live loops of the in-flight units.
- D5. Product first reads `level`, which every change already declares; no new field.

## Forward review

### Related changes

`admit-a-fallback-run-under-a-cpu-ceiling` (draft, `coding-loop/FR-1919`) holds the fallback host's admission this change relies on. `admit-a-lane-gate-run-by-measured-resources` (`deployment/FR-9174`) owns the local lane-gate admission. Lane lgauto-1218 owns admission by memory; lane lgfinish-1218 owns gate-verdict classification and slot warm and heal.

### Options

Two-way door: each part reverts alone. Routing in `lagrange-lane-gate` itself (forwarding a claim to 130 from 178's entry) was set aside: it would hold a seat process on 178 for the whole run. A new `kind:` field for tooling was set aside: `level` already says it.

### Load and time budget

A gate on 130 takes its CPU and memory off 178; the loop on 178 holds only an ssh client for it. A refused primary costs one more claim (seconds) before the fallback.

### Complexity

One sort key in the route, one spill clause in the loop's gate, one count query, one phase value, one sort key in the start order.

### Resource bounds

`remote_units/1` counts by owner among the in-flight units, bounded by the units on the host. The seats file grows by one row per product.

### Recursion and re-entry

The spill happens once; a fallback seat never spills further.

### Failure and degraded mode

A fallback host that refuses or does not answer leaves the gate to run here, as before. A loop killed while `remote` has an outcome and is no longer counted.

### Security and tenancy

The fallback host is reached with the fleet key over the existing route; it deploys, signs and pushes nothing.

### Public interface

The fleet row key `fallback: true`; the seat map's optional `fallback`; the loop phase `remote`; the route line `(fallback: no other seat has room)`; the wait line `N gating on a remote seat`.

### Observability

The route line and the loop's `route` map name the seat that ran the gate; `mix lagrange.loop status` shows the phase.

### Second and third step

Report the fallback host's CPU busy share in its seat report so the route skips a host at its ceiling without a claim.
