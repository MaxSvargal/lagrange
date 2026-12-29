## Why

On 2026-11-13 the orchestrator wanted the server loop kept off a change
that a local lane works on. On the host the loop's clone
(`~/loops/<repo>`) has a detached `HEAD`, so `mix lagrange.loop claim
CHANGE` stops with "detached HEAD names no branch to claim for; check out
a branch first" (`branch!/1` in `Mix.Tasks.Lagrange.Loop`). A lane on a
laptop cannot reach the loop database, so it cannot take the claim from
there either. `coding-loop/FR-241` makes a claim the only way a lane
keeps the loop off a change, and from the host that way is closed: the
server loop and a local lane ran the same change twice.

## What Changes

- **A claim for a named branch** (`coding-loop/FR-391`). `mix lagrange.loop
  claim --branch NAME CHANGE` takes the claim for the branch NAME from any
  checkout, the loop's detached clone included, and `release --branch NAME
  CHANGE` drops it. A claim made so belongs to NAME on any host: the lane
  that runs `release --branch NAME` from its laptop drops it, another
  branch is refused. The plain forms keep `coding-loop/FR-241`, including
  the refusal on a detached `HEAD`.
- **Claims are visible** (`coding-loop/FR-392`). `status` lists every claim
  with its change, branch, host and age, and `inbox` shows each claim the
  loop itself does not hold as one row, so a lane or an orchestrator sees
  what is taken before it starts.

## Non-Goals

- A claim by a name that is not a branch (`loop:...` is the watch's, and
  `freeze/...` belongs to `lapse-claims-without-a-heartbeat`).
- Reaching the loop database from a laptop; claims stay refs on the shared
  remote.
- Editing `coding-loop/FR-241` or `coding-loop/FR-344`; both are held by
  approved changes, so this change adds on top of them.
- Lapse and heartbeat rules for claims: a named claim lapses as any other.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-391` and `coding-loop/FR-392`.

## Impact

`packages/lagrange_loop`: `Lagrange.Loop.Claims` (a claimant named by
branch, a listing with details), `Lagrange.Loop.Status` (the claims
section) and `Lagrange.Loop.Inbox` (the claim rows), and the `claim` and
`release` commands in `Mix.Tasks.Lagrange.Loop`. The ids come from
`mix gatehouse.openspec.id_next coding-loop`; `coding-loop/FR-393` and
`coding-loop/FR-394` were reserved by a repeated call and stay unused.

## Consumers

- RESHER (`packages/lagrange_loop` through its `mix.exs` pin): the
  orchestrator keeps the server loop off a change a laptop lane works on,
  with one command from the host.
  Cost: one more flag on two commands, one more `status` section, rows in
  `inbox`.
  Escape hatch: the plain `claim` and `release` stay as they are.
- Reelsberry, Axonn: the same through their pin.
  Cost: as for RESHER.
  Escape hatch: as for RESHER.

## Open Questions

- `inbox` is the list of what waits on a decision; a claim is not one. The
  row is addressed to `none` with kind `claim` so `on_wait` does not fire,
  and a person may prefer `status` alone.
- A claim for a named branch has no checkout to test, so only the claim
  lapse of `coding-loop/FR-344` ends it when its lane vanishes.

## Evidence

- 2026-11-13, loop host: `mix lagrange.loop claim CHANGE` in
  `~/loops/<repo>` printed the detached-`HEAD` refusal; the loop and a lane
  then ran the same change.
- `Mix.Tasks.Lagrange.Loop.branch!/1`: reads `rev-parse --abbrev-ref HEAD`
  and raises on `HEAD`.
- `Lagrange.Loop.Claims.mine?/2`: compares `claimant on host`, so a claim
  taken on the host cannot be released by the same branch elsewhere.
