# SCR-002: the contract holds no scenario of aborted-fetch garbage in seat clones

Status: accepted

Recommended: add the ten scenario rows below to `contract.yaml`, for the requirements `testing/FR-2067`, `deployment/FR-2301` and `coding-loop/FR-2242` that this change's tasks 8.1 to 8.4 added and built.

## Trigger

Signature: gap
Criterion: testing/FR-2067, deployment/FR-2301, coding-loop/FR-2242
Iterations affected: none (incident on host 178, MEASURED 2026-12-08: 3650 `tmp_pack_*` files, 290 GB, in the seat-1 clone `/home/gate/lane-gate/resher`; design "Measurements, host 178")
Cost to date on this criterion: $0.00

## Current text

> The contract's `scenarios:` list ends at `testing/FR-1061/S2`.

## Why the loop cannot satisfy it

The change is approved, so its `contract.yaml` is read-only to a lane (the `readonly` step refuses the edit). The three requirements, their scenarios, the tests tagged with each scenario and the code are on lane `lane/lgtmppack-1208`; only the contract rows are missing.

## Fault layer

Contract

The contract predates the incident; the spec deltas and tasks were extended in the change, the contract cannot be by a lane.

## Proposed replacement

Append to `scenarios:`:

```yaml
  - id: testing/FR-2067/S1
    test: test/gatehouse/seat_garbage_test.exs
    app: gatehouse
  - id: testing/FR-2067/S2
    test: test/gatehouse/seat_garbage_test.exs
    app: gatehouse
  - id: testing/FR-2067/S3
    test: test/gatehouse/seat_garbage_test.exs
    app: gatehouse
  - id: deployment/FR-2301/S1
    test: test/lagrange_seat_fetch_test.exs
    app: lagrange_host
  - id: deployment/FR-2301/S2
    test: test/lagrange_seat_fetch_test.exs
    app: lagrange_host
  - id: deployment/FR-2301/S3
    test: test/lagrange_seat_fetch_test.exs
    app: lagrange_host
  - id: deployment/FR-2301/S4
    test: test/lagrange_seat_fetch_test.exs
    app: lagrange_host
  - id: coding-loop/FR-2242/S1
    test: test/lagrange/loop/health_pass/seat_disk_test.exs
    app: lagrange_loop
  - id: coding-loop/FR-2242/S2
    test: test/lagrange/loop/health_pass/seat_disk_test.exs
    app: lagrange_loop
  - id: coding-loop/FR-2242/S3
    test: test/loop_host_health_seat_disk_test.exs
    app: lagrange_host
```

## Behavior change?

**YES**

The rows put the new behaviour under the contract: the daily seat prune removes aborted-fetch files older than 6 hours and runs `git gc --auto` in each registered checkout and seat clone; every fetch of `lagrange-lane-gate` into a seat clone runs through `lagrange-seat-fetch` (one per clone, 600 s bound, its leftovers removed); the health pass alerts on a seat over 20 GiB or 1024 MiB of garbage.

## Blast radius

contained
Capabilities affected: testing, deployment, coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/testing/spec.md, specs/deployment/spec.md, specs/coding-loop/spec.md
- [x] tasks.md (section 8)
- [x] tests for the ten scenarios

## Alternatives considered

- A new change for the incident: refused by the lane's brief, which names this change, and it would split disk-space work across two changes.

## Decision

By: orchestrator (for MaxSvargal, standing grant 13)
Date: 2026-12-08
Rationale: accepted as recommended; the ten rows are appended to contract.yaml.
