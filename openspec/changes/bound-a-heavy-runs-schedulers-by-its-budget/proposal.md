## Why

On the check host every heavy prepush starts its test VMs with `+S 32:32`,
the host's whole core count, however many other heavy runs share the host.
`Gatehouse.Budget.Schedulers` divides the online schedulers by
`GATEHOUSE_SEATS` and takes 1 when it is unset
(`packages/gatehouse/lib/gatehouse/budget/schedulers.ex:146`). It does not
read `GATEHOUSE_HEAVY_RUNS`. `lagrange-prepush` sets `GATEHOUSE_HEAVY_RUNS`
and no `GATEHOUSE_SEATS`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush:518`).
So with three heavy seats, three runs each plan for 32 cores: 96 scheduler
threads, and each run's test lanes and `--max-cases` are sized from those
32 schedulers (`packages/gatehouse/lib/gatehouse/budget.ex:48`).

The change `admit-check-host-runs-by-a-core-budget` sets `GATEHOUSE_SEATS`
from the core budget for the runs that `lagrange-lane-gate` starts. That
change has not landed. It also leaves out the other ways a heavy run
starts: `lagrange-prepush` and the heavy queue.

A test that waits on a timer fails as a timeout when the host is
oversubscribed. `testing/FR-1349` reruns a failed step only when the
step's highest load is over the seat's ceiling, which is the load per CPU
times all the host's CPUs. A test step that fails on timeouts while the
host runs more than its admitted budget, but under that ceiling, is still
charged to the diff. The loop then spends a fix turn on a red the diff did
not cause. The measurements are under `## Evidence`.

## Evidence

MEASURED 2026-11-22 on the check host (32 cores, 62 GB), reported by the
orchestrator: with `GATEHOUSE_HEAVY_RUNS=3` and a lane gate budget of 40
cores (heavy weight 13), `ps` showed three heavy prepush test VMs at once,
each started with `-S 32:32`. A tmp-prune agent saw a load of 202. A red
prepush (run 2 of `fix/tmp-stale-sweep-1122`) failed only on
`gatehouse_openspec` timeouts and an id reservation error, neither caused by
its diff. At 03:53 the load was 37.

MEASURED 2026-11-22 03:55 on the check host, read only: `nproc` 32, load
52.17, 34.54 and 30.27; 44 `beam.smp` processes, 9 of them with
`-S 32:32`. The lane gate env files set `LANE_GATE_SEATS=8` and
`GATEHOUSE_HEAVY_RUNS=3`, and no weight variables.

MEASURED 2026-11-22 on the check host, read only, from the lane gate run
directories (they cover 2026-11-21 13:34 to 2026-11-22) and the
`prepush-*.exit` files of the last 3 days:

| Count | Runs |
|---|---|
| Prepush runs that finished | 267 |
| Green | 8 |
| Refused or busy (exit 75, 129 or 143) | 231 |
| Red (lane gate 25, `lagrange-prepush` 2, one interrupted run left out) | 27 |
| Reds whose failing tests are all timeouts | 2 (7.4%) |
| Reds with at least one timeout among the failing tests | 9 (33%) |
| Reds where timeouts are at least half of the failing tests | 8 (30%) |

In the reds with timeouts, the `affected` step ran a dozen test lanes at
once, each with `--max-cases 39` (or 33). In two of the reds a
`tree_guards` or `source_rules` step was a `testing/FR-1349` overload
rerun. No `affected` step was rerun.

## What Changes

- **`testing/FR-1478`: a heavy run's schedulers and test lanes follow its
  budget share.** The schedulers, lane count and cases of every heavy or
  light run come from its share of the host:
  - The share is the host's CPUs over the seats.
  - The seats are the core budget over the run's weight.
  - Without a budget, the seats are `GATEHOUSE_HEAVY_RUNS`.
  - It applies however the run starts: the lane gate, `lagrange-prepush` or
    the heavy queue.
  - The gate's own VM is started bounded too, so the lane and case counts
    it plans read the share and not the host.
- **`testing/FR-1479`: a red of timeouts alone under load over the budget
  reruns once and is marked `load-red`.**
  - A failed step whose failures are all timeouts, and whose highest load
    was over the host's core budget, reruns once alone, the way
    `testing/FR-1349` reruns.
  - A green rerun is reported `ENVIRONMENT (load-red)`.
  - A rerun that fails again with timeouts alone leaves the gate red with
    the verdict `load-red`. The loop does not charge that verdict to the
    diff.

Already covered, cited and not specified again:

| Concern | Covered by |
|---|---|
| `+S N:N` from the seats, an operator's `+S`, the off switch | `testing/FR-1284` |
| The loop sets `GATEHOUSE_SEATS` for its gate VMs and turns | `coding-loop/FR-419` |
| Rerun of a step that failed over the seat's ceiling | `testing/FR-1349` |
| A red outside the diff's reach never reaches the coder | `coding-loop/FR-627` |
| Heavy runs on one machine take turns | `testing/FR-935` |
| The lane gate's core budget and its weights | `admit-check-host-runs-by-a-core-budget` |

## Non-Goals

- Changing the core budget, the weights or how many heavy runs a host
  admits.
- Making the timed-out tests faster or less timer-bound. That is each test
  owner's work.
- The id reservation error in the same red. It is a separate fault, not a
  load fault.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: FR-1478 and FR-1479 are added.

## Impact

- `packages/gatehouse/lib/gatehouse/budget/schedulers.ex`: the seats
  fallback to `GATEHOUSE_HEAVY_RUNS`, and the gate VM's own bound.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush`
  and the heavy queue's start: `GATEHOUSE_SEATS` and the gate VM's
  `ERL_AFLAGS`, from the host's budget and the run's weight.
- `packages/gatehouse/lib/gatehouse/gates/overload.ex`: the timeouts-only
  test and the `load-red` report.
- `packages/lagrange_loop`: a `load-red` verdict starts no fix turn.
- No resource or migration changes.

## Metric

- The share of prepush reds on the check host whose failing tests are all
  timeouts, from the lane gate run logs over 3 days: baseline 7.4% (2 of
  27), target under 5%.
- Scheduler threads of heavy test VMs at once on the check host: baseline
  96 on 32 cores (three runs at `+S 32:32`), target at most the host's
  cores.
