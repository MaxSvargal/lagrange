## Context

The gates `test:PATHS` and `compile` come with
`route-a-focused-test-and-a-compile-to-the-check-host`. Its files are cited
below at `0efd95e1e`, the tip of `lane/ciroute-1125`, because main does not
hold them. This change is implemented only once that one is on main. The
requirement `deployment/FR-590` named below is that change's, and
`testing/FR-1533` is the one of `place-a-gate-on-the-first-free-seat`; both
are read at the same tip, and neither is on main.

## Evidence

MEASURED 2026-11-25 17:50 UTC by the orchestrator: 130.17.17.61 (16 cores,
31 GB) at loadavg 63 with 13 lanes, beam.smp of dev1 and dev2 about 1150%
CPU; 178.172.172.255 (32 cores) at loadavg 6; disk of 130 at 89%.

MEASURED 2026-11-25 18:18 to 18:38 UTC on 130, 40 samples 30 s apart of the
CPU ticks and working directory of dev1's own `beam.smp` processes:

| Where the VM runs | CPU-minutes in 1190 s |
|---|---|
| lane worktrees and their dependency trees (12 directories) | 84.1 |
| `loops` | 9.5 |
| all | 93.7 (4.7 cores), mean loadavg 67.8 |

This is a lower bound: a VM that started and ended between two samples is
not in it, and a VM's last part after its last sample is not either. A
process name does not tell a focused test from a compile or an OpenSpec
check; 5.7 of the 84.1 were this lane's own OpenSpec tools. Each of the 12
directories held 7.0 CPU-minutes on average (84.1 in all), from 0.1 to 28.0
(`core-1124/wt`). The CPU of a
gate on 178 belongs to another account's process and was not read; the
one gate log at hand (`~dev1/lanes/ciroute-gate2.log`, precommit, 178)
lists steps that add up to 2431 s of wall time.

READ 2026-11-25 18:19 to 18:54 UTC on 178, `/proc/loadavg`: 22.38 (5 and 15
minute 33.71, 26.00) at 18:19; 55.69, then 160.52, between 18:24 and 18:38
(times not stamped); 135.49 at 18:38:56; then 48.47, 60.70, 68.49, 56.95,
46.44, 29.59, 18.52 and 11.78 from 18:48:29 to 18:53:51, 46 s apart
(`~dev1/lanes/testoff-178load.log`; the readings before 18:48 are in the
lane's report only). A count of `beam.smp` of the gate account with their
`ps` CPU percentages was dropped: that figure is each process's lifetime
average, not its CPU at that moment, so the loadavg readings are the
evidence. So the idle host of 17:50 was not idle an hour later. The floor of 178 was read as 10 idle cores on 2026-11-25 by
`lane/ciroute-1125` (its report), so a load over 22 refuses a focused run.

READ in `/usr/local/bin/lagrange-lane-gate` on 178, dated Nov 22: its usage
line is `precommit|prepush|step:NAME|precommit-step:NAME`, so no focused gate
is converged there yet.

Read in the code:

- Main refuses `test:` and `compile`:
  `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:89`.
- A focused run is `mix test` with no scheduler or case bound:
  `lagrange@0efd95e1e:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:759`.
- `compile` sets no `MIX_ENV`:
  `lagrange@0efd95e1e:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:775`.
- A light gate takes the seats a precommit takes and the precommit floor:
  `lagrange@0efd95e1e:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:639`
  and
  `lagrange@0efd95e1e:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:694`.
- The client is a Mix task that falls back to running here:
  `lagrange@0efd95e1e:packages/gatehouse/lib/mix/tasks/gatehouse.remote.ex:95`.
- The seat keeps `deps` and every `_build` between runs:
  `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:723`.

## Decisions

### D1 The scheduler count bounds the cases too

ExUnit defaults `--max-cases` to twice the online schedulers, so
`+S N:N` bounds both, and the argv of `deployment/FR-590/S1` stays as it
is. N is `LANE_GATE_FOCUSED_CORES` (default 4), and a caller's `+S` in the
row's environment wins.

### D2 Own seats, off by default

`lagrange_loop_lane_gate_focused_seats` is 0, so a converge changes nothing
until an operator sets it. With it set, a focused seat is a clone of its own,
`<clone>-focused-N`, with its own warm build. Its heavy and precommit
neighbours cannot take it, and it cannot hold theirs.

### D3 Admission on a focused seat

Once a focused seat is free the run needs N idle cores. This differs from
`deployment/FR-590/S4`, which keeps the precommit floor. It applies only to
a run that takes a focused seat; with none configured FR-590 holds as
written. An approver who reads the two as in conflict has an SCR in that
change to write first.

### D4 A script, not a task

The lane needs git and ssh, not a VM. The script makes the tree with a
temporary index (`git add -A` into it, `git write-tree`, `git commit-tree`),
so the worktree's index and branch are not touched. The seat, repository and
mirror come from `~/.config/lagrange/lane-run.env`, written by the role. It
refuses a busy seat after its wait, exit 75, and never runs the gate here.

## Risks / Trade-offs

- A focused seat on a busy host is refused. The lane then waits, as it waits
  for its precommit now; it does not run the test on 130.
- The seat compiles whatever differs from the last lane's tree. Own clones
  make the cost repeat per lane switch, not per run. `deployment/FR-1523` is
  the answer to that cost and is not built.

## Open Questions

- Which N and which number of focused seats 178 gets: an operator's choice
  after a week of the load readings above.
