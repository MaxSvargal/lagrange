## Context

The queue, `Route.decide/4`, `Remote.run/2` and `mix host.fleet seats` exist.
The workstation lacks seats and a full verdict record. Per the user's
experience rule, no step refuses a run: a failed seat read leaves an empty
list and the run stays local.

## Decisions

### D1 Install asks the fleet through its task

`Gatehouse` cannot depend on `lagrange_host`. `Gatehouse.Seat.install/2` runs
`mix host.fleet seats` in the main checkout when `mix help host.fleet`
lists it, through the seat's runner override already used for `launchctl`
(`Gatehouse.Config.override(:seat)`). The file is written by that task and
merged by seat name, never replaced. With no such task or no fleet file it
prints one line naming why, and exits 0.

### D2 No new route

Listing seats is the whole routing change. `Route.decide/4` already sends a
run to the seat that finishes first, and passes over a seat over its ceiling
when another is under (here the Mac at load 20 over 14).

### D3 The verdict is recorded where the run ends

`Remote.run/2` records `Gatehouse.Verdicts.record/2` with the host's tree and
gate, `ok` or `failed`, and the seat name, as `Remote.settle/3` does, for
every started run whose status is not 255. A prepush of the clean HEAD whose
tree matches still records the HEAD pass.

## Reuse record

Candidates read: `Gatehouse.HeavyRun.Route`, `Gatehouse.HeavyRun.Remote`
(`seats/2`, `run/2`, `settle/3`), `Lagrange.Loop.Gate.Route`,
`Gatehouse.Seat`, `LagrangeHost.Fleet.workstation_seats/1`, `mix host.fleet seats`.
All reused; nothing is copied.

## Enforcement

Tests in the oracle sense of the tasks; no runtime check beyond them.

## Risks

- A stale seats file names a retired check host: the route passes over a seat
  that does not answer, within 20 s.
