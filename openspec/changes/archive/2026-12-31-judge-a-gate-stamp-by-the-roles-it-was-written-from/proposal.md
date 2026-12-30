## Why

At 17:38 on 2026-12-29 the inbox asked for a converge of the gate scripts of loop host 178, under two names of that host, while its own source record named the pin. The host had converged itself: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-self-converge:78` moves the source record alone when no role differs between two commits, and the scripts keep the stamp of the commit that wrote them. `packages/lagrange_loop/lib/lagrange/loop/health_pass/delivery.ex:186` asks only whether the stamp holds the pin, so each landing without a role gives a false alert after an hour.

## What Changes

- **`coding-loop/FR-12415`: a stamp older than the pin is no alert while the roles of both commits are the same.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-12415 (added).

## Non-Goals

- Writing a new stamp on each landing: a stamp names the commit its scripts came from.

## Metric

- False `delivery:stamp:` alerts in a day: 2 of 3 seen on 2026-12-29; target 0.

## Impact

- `lagrange_loop`: `lib/lagrange/loop/health_pass/delivery.ex`.
