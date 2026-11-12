## Why

On 2026-11-12 on the loop host, 40 claims (`refs/claims/<change>`) held by
local lanes whose worktrees had been deleted blocked three prioritized
changes for a day. `Claims` lets a claim lapse only when it is older than
an hour, its holder is on the same host as the reader, and the holder is
gone (`claims.ex`, `lapsed?/1`). The watch runs on the server, the lanes
ran on the orchestrator's machine, so `coding-loop/FR-241` never counted
those claims as gone ("a claim whose holder is elsewhere SHALL never count
as gone"). The orchestrator ran `mix lagrange.loop release --force CHANGE`
once per change until the three changes could start, and nothing told it
which claims were stale.

## What Changes

- **A claim has a heartbeat** (`coding-loop/FR-344`). A holder, on any
  host, refreshes its claim while it is alive: the watch on every tick for
  the claims it holds, a lane through `mix lagrange.loop claim CHANGE` and
  `mix gatehouse.openspec.task_commit`. A claim not refreshed for the
  lapse (`claim_lapse`, default 6 hours) counts as none on every host; the
  same-host rule of `coding-loop/FR-241` (one hour, holder gone) stays.
  A claim whose holder is `freeze/NAME` never lapses.
- **The watch reports what lapsed, once** (`coding-loop/FR-344`). One
  orchestrator inbox item per lapsed claim names the change, the holder,
  its host and the age; the claim is replaced by the next claimant as for
  a gone holder.
- **`release` takes many** (`coding-loop/FR-345`). `mix lagrange.loop
  release [--force] CHANGE...` drops each named claim, and `release
  --holder NAME` drops every claim held by that holder, so forty claims
  take one command.

## Non-Goals

- Changing how the requirement id claims (`verification/FR-1158`) lapse.
- Releasing a freeze claim without naming its holder exactly.
- Editing `coding-loop/FR-241`, which an approved change holds; this change
  adds the lapse on top of it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-344` and `coding-loop/FR-345`.

## Impact

`packages/lagrange_loop`: `Lagrange.Loop.Claims` (refresh, `lapsed?/1`, a
holder filter), `Lagrange.Loop.Watch` (refresh on the tick, the inbox
item) and the `release` command in `Mix.Tasks.Lagrange.Loop`;
`packages/gatehouse_openspec` for the refresh in `task_commit`. The ids
come from `mix gatehouse.openspec.id_next coding-loop`.

## Consumers

- RESHER (`packages/lagrange_loop` through its `mix.exs` pin): its prioritized changes no longer wait a day on claims of deleted lanes of another host.
  Cost: one extra ref update per held claim per tick and per task commit.
  Escape hatch: `claim_lapse` set high, and `release --force`.
- Reelsberry, Axonn: the same through their pin.
  Cost: as for RESHER.
  Escape hatch: as for RESHER.

## Open Questions

- The lapse of 6 hours assumes a lane commits a task at least that often;
  a lane that works longer without a commit refreshes with `mix lagrange.loop
  claim CHANGE`. A person may prefer another default or a refresh from the
  lane's session hook.

## Evidence

- 2026-11-12, loop host: 40 claims of local lanes with deleted worktrees
  blocked three prioritized changes for a day until
  `release --force` ran once per change.
- `claims.ex` `lapsed?/1`: `host == host()` and `gone?/1`.
- `coding-loop/FR-241`: "A claim whose holder is elsewhere SHALL never
  count as gone."
