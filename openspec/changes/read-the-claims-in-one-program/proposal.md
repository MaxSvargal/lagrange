## Why

A watch tick on the loop host takes 20 s to 140 s against a budget of 30 s (the brief of 2026-12-30), and its samples name `Lagrange.Loop.Claims.tend/2`. MEASURED 2026-12-30 on a copy of the shared repository's 109 claims, all held by the loop, at a load of 43: each read of the claims (`packages/gatehouse_openspec/lib/gatehouse/open_spec/id_claims.ex:62`) starts one `git cat-file` per claim, 1.2 s, and a tick reads them twice. The tick then pushes all 109 again, however young they are, and the server's `pre-receive` starts one `git rev-parse` for each.

## What Changes

- **`coding-loop/FR-12473`: a read of the claims starts the same number of programs** however many there are.
- **`coding-loop/FR-344`: the watch refreshes a claim of its own once it is half an hour old**, not on every tick. A claim counts as gone after an hour and lapses after six.

## Non-Goals

- The other named places: `Watch.base/4`, `beside:answers` and `beside:after` start nothing per claim, and what they cost follows the store's rows, which the live measurement of `read-a-ticks-history-once` 3.1 shows.
- One read of the claims for both the refresh and the start: the second read sees what the refresh lost to another holder.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-12473`; MODIFIED `coding-loop/FR-344`.

## Impact

- `gatehouse_openspec`: `packages/gatehouse_openspec/lib/gatehouse/open_spec/id_claims.ex`.
- `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/claims.ex`.

## Consumers

- The person who waits for a change: the watch starts and answers sooner.
  Cost: `status` shows a claim of the loop as up to half an hour old.

## Metric

| Item | Baseline (measured 2026-12-30 on the copy) | Target |
|---|---|---|
| `Claims.tend/2` and `Claims.live/2` over 109 claims | 4.0 s to 5.2 s | 500 ms |
