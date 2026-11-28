## Why

The memory ratchet judges a step's peak against a baseline row (`verification/FR-905`), but the peak depends on the host that ran the step. `registries` peaked 56 MB in a prepush on check host 178 and 163 MB in the commit hook on loop host 130, the same step on the same code. The bound is `2 x row + 100 MB` (`lagrange@b95fb3eac:packages/gatehouse/lib/gatehouse/memory.ex:100`), 144 MB for the old row of 22, so the commit hook refused loop task commits on 130 while the check host passed them. Main `b95fb3eac` raised the row to 56 by a person commit, which makes the bound 212 MB, and which only moves the problem: a row set from one host's peak is wrong on the other.

Open drafts checked first (`memory` over open proposals): `derive-a-hosts-gate-settings-from-its-facts` and `grade-staging-outside-the-watch-tick` mention memory as a host fact, not the ratchet; none covers a per-host peak.

## Evidence

- MEASURED 2026-11-28, from the commit message of `lagrange@b95fb3eac` (`ops/baselines/memory.tsv`, row `registries 56`): "registries peaked at 163 MB against its baseline of 22 MB" in the commit hook on loop host 130 (bound-every-gate-wait 1.2, 1.3, 4.1 and other runs), over the bound 2 x 22 + 100 = 144 MB; the train prepush on check host 178 measured 56 MB for the same step.
- Code: the judgement is `mb > 2 * base + @slack_mb` with `@slack_mb 100` (`lagrange@b95fb3eac:packages/gatehouse/lib/gatehouse/memory.ex:100`, `:12`), with no host in the row or in the test.
- The row file has one column per step (`ops/baselines/memory.tsv`).

## What Changes

- **`verification/FR-1587`: a memory row is judged only on the host kind that measured it.** A row names the host kind it was measured on (`check` or `loop`). Gatehouse judges a step's peak against the row only when the run's host kind equals the row's; on another kind it records the peak and prints it as informational, and never fails the step. `mix gatehouse.memory --write` writes the row for the kind of the host it runs on. A step with a row for the other kind only, or none, is not judged.

## Non-Goals

- Raising or lowering any row.
- Changing the `2 x row + 100 MB` bound.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1587`, beside `verification/FR-905`.

## Consumers

- `packages/gatehouse/lib/gatehouse/memory.ex`: every precommit and prepush gate.
  Cost: a memory regression that shows only on a loop host is not caught there; the check host catches it.
  Escape hatch: a row for the loop kind can be written by `mix gatehouse.memory --write` on a loop host.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Loop commits refused by a memory row measured on the check host | at least 3 runs (bound-every-gate-wait 1.2, 1.3, 4.1) | 0 |

## Impact

- `packages/gatehouse/lib/gatehouse/memory.ex`, `ops/baselines/memory.tsv` (a kind column, bookkeeping entry kept).
