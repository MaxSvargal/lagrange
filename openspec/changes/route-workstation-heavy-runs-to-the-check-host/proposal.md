## Why

The operator's workstation runs every heavy run itself. MEASURED 2026-11-22
12:00 MSK:

- The workstation seat (`seat: "mac"`, registered by `mix
  gatehouse.seat.install`, `GATEHOUSE_LOAD_PER_CPU=1.0`, 14 cores) lists no
  heavy seat, so each `mix gatehouse.heavy -- mix prepush` runs locally. The
  Mac sat at load 20 on 14 cores, and a Lagrange prepush there ran over 80
  minutes.
- At the same moment check host 178 (32 vCPU, lane gate `lagrange-lane-gate
  REPO prepush < BUNDLE`) was at load 5 with 89% idle.
- Agents bundled the tree and ran `ssh` to 178 by hand, then imported the
  verdict by hand.

The routing code already exists and does not care what kind of host asks:
`Gatehouse.HeavyRun.Queue` calls `Gatehouse.HeavyRun.Route.decide/4` for any
seat that has `Remote.seats/1` (`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:965`),
and `mix host.fleet seats` writes `~/.config/lagrange/heavy-seats.exs`
(`deployment/FR-484`). Two gaps keep the workstation out:

- Nothing at install time lists the check hosts. `Gatehouse.Seat.install/2`
  registers the repository and writes the prune agent only
  (`packages/gatehouse/lib/gatehouse/seat.ex`), so a workstation that never ran
  the fleet command has an empty seat list and `Route` has nothing to weigh.
- A routed run records a verdict only for a prepush of a clean HEAD whose host
  tree matches (`Gatehouse.HeavyRun.Remote.run/2`). A dirty working tree, or
  a gate other than prepush, leaves no `Gatehouse.Verdicts` row, so landing
  needs a hand import.

Assumption: the evidence names `seat.exs`; no file of that name exists in the
tree, so this draft treats it as the seat registry
(`~/.config/lagrange/seat-repos`) plus the seats file the route reads.

## What Changes

- **Install lists the fleet's check hosts** (`testing/FR-1540`). `mix
  gatehouse.seat.install` writes the user's seats file from the fleet when the
  repository can read one, keeps any seat already there, and when it cannot
  says so and succeeds.
- **A workstation heavy run goes through the route** (`testing/FR-1513`). With
  seats listed, a heavy run on a workstation seat is decided by `Route.decide/4`
  as on a loop host, and goes to the check host as a lane-gate bundle when that
  finishes first.
- **The verdict comes back and is recorded** (`testing/FR-1514`). A routed run's
  ended verdict is recorded on its tree for any gate and any tree, so the landing
  needs no hand import.

## Capabilities

### Modified Capabilities

- `testing`: adds `testing/FR-1540`, `testing/FR-1513` and `testing/FR-1514`.

## Impact

- `packages/gatehouse`: `Gatehouse.Seat.install/2`, `mix gatehouse.seat.install`,
  `Gatehouse.HeavyRun.Remote.run/2` (verdict record).
- The workstation: one `mix gatehouse.seat.install` after the fleet changes.
  Escape hatch: `GATEHOUSE_LOCAL_ONLY=1`.

## Non-Goals

- Steal-aware capacity of a host: draft
  `count-a-hosts-effective-cores-in-its-load-rules` (`deployment/FR-538`) owns it.
- A new routing rule: `Route.decide/4` is unchanged, including the tie order.
- Routing a light run (`mix precommit`) differently: `testing/FR-935` stands.
- The workstation's SSH keys and `known_hosts`: `deployment/FR-484` and the person.
- Lowering the Mac's own ceiling.

## Overlap

- `route-heavy-runs-to-every-check-host-of-the-fleet`: provides `mix host.fleet seats`
  and the user seats file; this change calls it and must not change its format.
- `route-heavy-runs-to-the-seat-that-finishes-first`: its route picks the seat a
  workstation heavy run goes to; this change sends the run through it unchanged.
- `count-a-hosts-effective-cores-in-its-load-rules` (draft): changes how a check
  host measures load; the route reads its report as before.

## Consumers

- Agents on the workstation: a prepush goes to an idle check host with no manual
  bundle. Cost: one install run; a bundle's transport time. Escape hatch:
  `GATEHOUSE_LOCAL_ONLY=1`.
