## Context

`testing/FR-1284` bounds each gate and test VM with `+S N:N`, where N is the
online schedulers over `GATEHOUSE_SEATS`. Only the loop
(`coding-loop/FR-419`) and, once `admit-check-host-runs-by-a-core-budget`
lands, `lagrange-lane-gate` set `GATEHOUSE_SEATS`. A prepush that
`lagrange-prepush` or the heavy queue starts has none, so N is the host's
CPUs.

The gate VM is unbounded as well. `Gatehouse.Budget.inputs/1` reads
`System.schedulers_online/0` in the gate VM, so the lanes and
`--max-cases` it plans for the `affected` step are sized for the whole
host. Each lane is a `mix test` VM of its own. On the check host one
`affected` step held about a dozen lanes at once, each with
`--max-cases 39`, and three heavy runs did this together.

`testing/FR-1349` (`packages/gatehouse/lib/gatehouse/gates/overload.ex`)
samples the load during each step and reruns a failed step whose highest
load is at or over the seat's ceiling, which is the load per CPU times the
CPUs (`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:150`). That
ceiling is a host figure. A run admitted under a core budget of 40 on 32
cores can be overloaded for its own timers well under it.

## Goals / Non-Goals

Goals: every heavy and light run plans for its own share on every start
path. A timeouts-only red under load over the budget is treated as the
environment's fault, once.

Non-goals: new weights or budgets, a different admission rule, and timer
changes inside the tests.

## Decisions

### D1. One seats rule in `Gatehouse.Budget.Schedulers`

`seats/1` in `packages/gatehouse/lib/gatehouse/budget/schedulers.ex` takes
the order of `testing/FR-1478`:
- `GATEHOUSE_SEATS`.
- Else `GATEHOUSE_BUDGET_CORES` over `GATEHOUSE_RUN_WEIGHT`.
- Else `GATEHOUSE_HEAVY_RUNS` for a heavy run.
- Else 1.

The starters export the budget and the weight, not a computed seat count.
That keeps the rule in one tested place, and the lane gate's own
computation of `deployment/FR-531` gives the same number. The CPUs stay
`Seat.cpus/0`, which honours a cgroup bound.

Alternative: compute the seats in each shell starter. Rejected: three
copies of one division, and the third (the heavy queue) is Elixir.

### D2. The gate VM is bounded by its starter

`lagrange-prepush` starts the gate through `systemd-run`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush:470`).
It adds the budget and weight variables of D1, and `--setenv=ERL_AFLAGS=`
with the flags that a new task, `mix gatehouse.vm_flags`, prints from
`Gatehouse.Budget.Schedulers` for that env. The task is the one place the
shell reads the rule from. The heavy queue's start does the same through
`Gatehouse.Budget.child_env/3`. Once the gate VM's
`System.schedulers_online/0` reads N, the counts that already read it
follow with no further change: `Budget.inputs/1`, `SuiteChecks`,
`Closure`, `Load`, the lanes' idle reader and the mutation runner.

The host role renders `LANE_GATE_CORES` and the two weights into the
prepush env next to the lane gate's env, from
`lagrange_loop_lane_gate_budget`.

### D3. `load-red` beside the overload rerun

`Gatehouse.Gates.Overload.apply/4` already holds each step's `load_max`.
It gains a second test, checked after `overload?/3` and only when that one
did not rerun the step:
- The step is `:failed`.
- `load_max` is over the budget cores (or the seat's CPUs).
- Its failures are all timeouts.

A failure is a timeout when its block holds `ExUnit.TimeoutError`, an exit
with reason `:timeout`, or when the step's own bound killed it. The rerun
reuses the existing rerun path, so the seat choice and the single-rerun
count are shared. The report kind is `:load_red` and the event is
`step_load_red`.

A second timeouts-only red ends the gate with the verdict `load-red`.
`Lagrange.Loop.Gate` maps it to `environment: :load_red`, and the runner
parks the run through the existing environment branch with a requeue once
the seat's load is under the budget. It starts no coder turn, and the red
does not count toward the lane's red limit.

## Risks / Trade-offs

- A test that is truly slow because of the diff can hide as `load-red` for
  one requeue. The requeue runs on a calm host, where a real slowdown is red
  again and is charged as usual.
- Fewer schedulers lengthen a lone run on an idle host. With budget 40 and
  weight 13 a lone heavy run gets 10 of 32 cores. The prepush wall time is
  measured before and after (task 3.2). The budget, not this change, is the
  lever if it grows.
