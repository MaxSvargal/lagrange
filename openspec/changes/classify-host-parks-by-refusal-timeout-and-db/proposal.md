## Why

`coding-loop/FR-715` (change `hold-a-stream-only-for-the-parks-its-agents-caused`) reads a park as a host park only by the load per core at park time or by a recorded cause. A host fault that leaves no load figure at park time still counts against the stream's agents, and the breaker holds a stream that did nothing wrong.

The breaker that holds the stream is `packages/lagrange_loop/lib/lagrange/loop/stream_cost.ex:107`; the measurement is under `## Evidence` below.

## Evidence

Measured 2026-11-22 12:10 MSK on the RESHER loop on dev1:

- Stream `core` was held because it "parks 0.8 of its last 10 tasks, over park_ceiling 0.3". The hold kept changes 12, 176, 197 and 208 from starting, and through 12 also 13, 14, 179 and 181.
- The parks came from the host, not from the changes. dev1 sat at load 50 on 16 cores against a ceiling of 24, gates hit timeouts, and the loop database was near its connection limit.
- The orchestrator lifted the hold by hand with `resume --stream core`.

## What Changes

- **Four host fault classes read as host parks** (`coding-loop/FR-809`). A park whose recorded reason is a gate refused for load, a gate timeout under overload, database connection exhaustion or no free seat reads as cause `host`, whether or not a load figure was recorded.
- **Each class is counted on its own** (`coding-loop/FR-1502`). The host item of `coding-loop/FR-716` names the classes and the count of each, so the steward sees which fault the host has.

## Non-Goals

- The window, `park_min` and the own-parks rule: `coding-loop/FR-715` owns them.
- Fixing the load, the database pool or the seat count: the host owner does.
- Changing the approved change `hold-a-stream-only-for-the-parks-its-agents-caused`: it is read-only.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-809` and `FR-1502`, the cause read of a park and the host item.
