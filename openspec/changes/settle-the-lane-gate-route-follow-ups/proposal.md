## Why

`stop-the-route-fallbacks-a-ready-seat-does-not-need` (`coding-loop/FR-770` to `FR-773`, landed on main) left three risks as draft texts in the report of lane `lgroute-1128` (`~/lanes/lgroute-1128.md`, D1 to D3). Each is a follow-up of one landed requirement and each is a small rule; they share the route and the seat report, so they share one change.

- **D1, the seat report holds seat 1 (`FR-771`).** `lagrange-lane-gate REPO heavy seat` moves an idle first clone under seat 1's lock directory, at most once per five minutes, for up to about 15 s (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:225-243`). A precommit claimed in that window takes another seat, or exits 75 when every other seat is held. No refusal naming the seat report as the holder has been counted yet.
- **D2, a borrowed tie has no transport (`FR-772`).** A borrowed figure is weighed without its transport (`packages/gatehouse/lib/gatehouse/heavy_run/route.ex:77-81`). When the transport median grows (a slow link, a large bundle), a seat with no figure of its own can win runs that finish later.
- **D3, a self seat by alias (`FR-773`).** `Remote.self?/1` compares the host with `localhost`, the host name and the interface addresses; no name is resolved (`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:70-95`). A hand-back row by an SSH alias of this host (a `Host` entry of `~/.ssh/config`) is still asked over SSH. The loop host's row is an IP literal and is covered.

## What Changes

- **`coding-loop/FR-1634`: the seat report moves the first clone only when another seat is free.** The move of `FR-771` runs when a seat other than 1 is unheld; with every other seat held it is skipped until the next report. The move writes one log line when it ran, so refusals that name it can be counted.
- **`coding-loop/FR-1635`: a borrowed tie drops at most 60 s of transport, and the route counts the cases.** The transport a borrowed figure drops is capped at 60 s, and the route line of a run whose remote figure was borrowed carries the run's wall once it ends, beside the local estimate, so runs that finished later than the local estimate are countable.
- **`coding-loop/FR-1636`: a seat row by an SSH alias of this host is the local seat.** `Remote.seats/2` reads the alias's `hostname` from `ssh -G ALIAS` (no connection is made) and drops the row when that is this machine as `self?/1` defines it.

## Non-Goals

- The by-name send of `FR-770`, the kind name of `FR-772`, or the rule that a tie goes to the lower load per core.
- Resolving a name that is not an SSH alias.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1634`, `FR-1635` and `FR-1636`, beside `coding-loop/FR-771` to `FR-773`.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Precommit refusals that name the seat report as the holder of seat 1 (2026-11-28) | not counted | 0 |
| Borrowed-figure runs finished later than the local estimate | not counted | counted, none over 60 s of dropped transport |
| Self-asks over SSH by an alias row | not counted | 0 |

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` (a host file: it takes effect after a converge), `packages/gatehouse/lib/gatehouse/heavy_run/route.ex`, `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex`.
