## Why

The owner's rule (2026-12-04, translated): checks "must not interfere with each other in the loop" and "do not slow down later work in ANY way".

On 217 the checks get ten times a coder's CPU share. `packages/lagrange_host/priv/ansible/roles/loop_host/templates/prepush.slice.j2:6` and `packages/lagrange_host/priv/ansible/roles/loop_host/templates/heavy.slice.j2:6` set `CPUWeight=1000`; the loop's run units, where coder turns and their in-slot gates run, sit in `lagrange-runs.slice` at the default 100. 217's load stays at 26 to 32 on 16 cores, and the turn admission then holds every new coder turn ("waiting: load 26.9 over 16 cores", 2026-12-04 14:40). Over 24 h 20 turns waited 16,739 s on load (median 352 s, max 2,749 s). Review `docs/harvest/async-checks-review-2026-12-04.md`, W6.

## What Changes

- **Coders above checks (`loop-host/FR-1551`).** The `loop_host` role writes a `lagrange-checks.slice` for every gate, proof and heavy run, at `CPUWeight=50`, `IOWeight=50` and a `CPUQuota` of three quarters of the cores, and runs its processes at nice 10. The coder turns stay in `lagrange-runs.slice`, raised to `CPUWeight=1000`. `prepush.slice` and `heavy.slice` take the checks' weight.
- A check started from a run unit is started in `lagrange-checks.slice` (`systemd-run --slice`), not inside the run unit.

## Non-Goals

- Whether turns wait on load at all: `start-work-by-server-load-only`.
- Moving checks to another host: `build-and-test-only-on-the-check-host`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `loop-host`: `loop-host/FR-1551` added.

## Consumers

- Every loop host the `loop_host` role converges, 217 first.

## Impact

- `lagrange_host`: the `loop_host` role's slice templates and defaults; `lagrange-lane-gate`.
- `lagrange_loop`: the gate call in `Lagrange.Loop.Gate` starts its unit in the checks slice.
