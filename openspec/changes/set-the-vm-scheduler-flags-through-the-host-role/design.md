## Context

`Gatehouse.Budget.child_env/2` (`testing/FR-908`) gives a gate's child
VMs the busy-wait flags; the approved `testing/FR-1284` adds `+S N:N`
with N = max(2, schedulers / `GATEHOUSE_SEATS` / units), and
`coding-loop/FR-419` makes the loop pass `GATEHOUSE_SEATS` and those
flags to its gate checks and coder turns, keeping a value its own
environment already sets.

The `loop_host` role starts the other VMs:

- `files/lagrange-prepush` reads `prepush.env` and starts `mix prepush`
  with `systemd-run --user ... --setenv=...` in `prepush.slice`;
- `files/lagrange-lane-gate` reads `lane-gate-<repo>.env` and starts
  `mix gatehouse.run` the same way in `lagrange-runs.slice`;
- `Lagrange.Loop.ServiceUnit` and `Lagrange.Loop.Watch` start the loop's
  units with `EnvironmentFile=-~/.config/lagrange/loop.env`. No task of
  the role writes that file; on the loop host it exists, is empty and has
  mode 0600.

None of the three sets `GATEHOUSE_SEATS` or `ERL_AFLAGS`.

## Measurements

MEASURED 2026-11-14 16:43:41 UTC on the loop host, read-only, while the
A/B below ran:

```
timeout 120 ssh dev1@130.17.17.61 'nproc; cat /proc/loadavg;
  cat /proc/pressure/cpu /proc/pressure/memory /proc/pressure/io | grep some;
  pgrep -c beam.smp; pgrep -af beam.smp | grep -c "sbwt none";
  pgrep -af beam.smp | grep -c "gatehouse.run precommit";
  pgrep -af beam.smp | grep -c "mix prepush"'
```

| Reading | 16:43:41 UTC | 16:28 UTC (same counts, earlier) |
| --- | --- | --- |
| cores | 16 | 16 |
| load 1 / 5 / 15 min | 128.36 / 123.81 / 130.08 | 123.13 / 124.69 / 136.79 |
| CPU pressure `some avg10` | 73.82% | 75.97% |
| memory, IO pressure `some avg10` | 0.09%, 1.83% | 0.00%, 0.84% |
| `beam.smp` processes | 55 | 51 |
| of them with `+sbwt none` | 7 | 10 |
| `gatehouse.run precommit` VMs | 10 | 11 |
| `mix prepush` VMs | 3 | 7 |

The host is CPU-bound, not memory- or IO-bound. The `+sbwt none` count
reads the command line only; a VM given the flags through `ERL_AFLAGS`
alone is not counted, so it is a floor.

The A/B this change waits for was started on 2026-11-14 at 16:30:10 UTC
by the coordinator, not by this change's author: user unit
`lagrange-ab-busywait` in `lagrange-runs.slice`, script
`~/loops/logs/ab-busywait.sh`, results appended to
`~/loops/logs/ab-busywait.txt` (start line
`start 2026-11-14T16:30:11Z head=0a76b40c5`). It runs
`MIX_ENV=test mix test test/gatehouse/heavy_run test/gatehouse/tests --seed 0`
in `packages/gatehouse` of a loop worktree: one warm-up, then three pairs
of `ELIXIR_ERL_OPTIONS` empty and
`+sbwt none +sbwtdcpu none +sbwtdio none`, recording wall, user and sys
seconds, the test and failure counts, and the one-minute load at each
run's end. Its numbers are not in this change yet; task 1.1 records them.
At 16:43:41 UTC the file held one result, the warm-up:
`warmup rc=2 wall_user_sys=765.78 344.91 51.42 tests= load=119.20`. The
exit 2 with no test count line is unexplained here; task 1.1 reads the
pairs' counts before using any of them.

## Decisions

### D1. The role hands over seats, not a scheduler count

The role writes `GATEHOUSE_SEATS` and the busy-wait flags, never `+S`.
`testing/FR-1284` treats a `+S` already in `ERL_AFLAGS` as the
operator's and keeps it, so a `+S` written by the role would reach every
child VM unchanged and drop the division by units for test lanes. Seats
let the one formula of `Gatehouse.Budget.vm_flags/1` (design D2 of the
approved change) bound every child VM.

`lagrange_vm_seats` defaults to `ansible_processor_vcpus`: on a host
whose loops, prepushes and lane gates run more VMs than it has cores,
one seat per core gives the floor share of 2, the only share measured.
This answers that change's open question (b): one host-wide count,
which `coding-loop/FR-419` keeps over each loop's own turn limit because
it arrives in the loop's environment. On the loop host both give 2.

Alternative rejected: the sum of the turn limits, prepush seats and
lane-gate seats. The turn limit is a runtime setting in the loop's store
(`Lagrange.Loop.Limits.turns/0`), which the role cannot read.

### D2. Where the role writes

- `prepush.env.j2` gains `PREPUSH_VM_SEATS` and `PREPUSH_VM_AFLAGS`;
  `lane-gate.env.j2` gains `LANE_GATE_VM_SEATS` and `LANE_GATE_VM_AFLAGS`.
  Each entry adds `--setenv=GATEHOUSE_SEATS=...` and
  `--setenv=ERL_AFLAGS=...` only when the value is not empty, so an
  empty value leaves the unit's environment as it is today.
- A new task file `vm_env.yml` writes a block between
  `# BEGIN lagrange_vm (deployment/FR-397)` and its `END` line into
  `~/.config/lagrange/loop.env` with `ansible.builtin.blockinfile`,
  keeping the file's owner and mode 0600 and every line outside the
  block. With both variables off it removes the block.

### D3. The default waits for the A/B

`lagrange_vm_busy_wait` is `off` in the role's defaults only after task
1.2 accepts the result of task 1.1. Accepted means, over the three pairs:

| Measure | Bound |
| --- | --- |
| median user + sys seconds, `off` against `default` | at least 5% lower |
| median wall seconds, `off` against `default` | no more than 5% higher |
| test and failure counts | equal in every run |
| one-minute load at the end of the two runs of a pair | within 20% of each other, or the pair is not counted |

At least two counted pairs are needed. Not accepted, or too few pairs,
means the default stays `default`, `lagrange_vm_seats` ships alone, and
the result is written as a finding against `testing/FR-908`, which sets
the same flags on child VMs without a measurement of its own.

The arms of each pair run in a fixed order (default first), so a rising
or falling load favours one arm; the load bound above is the guard.

### D4. Off switches

`lagrange_vm_seats: 0` writes no seats and `lagrange_vm_busy_wait:
default` writes no flags, in all three places. A host that needs the VM
default for one run keeps `GATEHOUSE_VM_SCHEDULERS=off` of
`testing/FR-1284`.

## Thresholds

| Measure | Today (MEASURED 2026-11-14) | Target after converge |
| --- | --- | --- |
| `beam.smp` processes with `+sbwt none` on the command line, of all | 7 of 55 | every gate, prepush, lane-gate and loop VM, read through `/proc/<pid>/environ` as well |
| child VMs of a prepush with more than 2 schedulers | every one (no seats) | none on the loop host |
| CPU pressure `some avg10` at a comparable load | 73.82% at load 128 | lower; recorded, no bound until 1.1 |

## Prior Art

- Erlang/OTP `erl` reference, `+sbwt`, `+sbwtdcpu`, `+sbwtdio`: busy
  wait keeps idle schedulers spinning before they sleep, which the
  manual describes as a trade of CPU for latency; `none` turns it off.
- RabbitMQ's runtime tuning guide recommends `+sbwt none` (and the dirty
  variants) where the node shares CPU with other processes or runs under
  a CPU limit. The same reason applies to 50 VMs on 16 cores.
- systemd `systemd-run --setenv` and `EnvironmentFile=-`: the entries and
  the loop's units already use both; this change adds values, not
  mechanisms.
- Ansible `blockinfile`: the common way to own part of a file others also
  edit.
- OTP 23 and later size online schedulers by the cgroup CPU quota.
  Rejected here: the slices set no `CPUQuota`, and a quota on a slice
  throttles every VM in it at once; whether the BEAM reads the quota of
  a parent slice was not verified.

## Reuse Record

- Reused: `Gatehouse.Budget.vm_flags/1` and the share of
  `testing/FR-1284` (no formula in the role); `coding-loop/FR-419`'s
  rule that a value in the loop's environment is kept; the
  `EnvironmentFile=-` of `Lagrange.Loop.ServiceUnit` and
  `Lagrange.Loop.Watch`; the env templates and `--setenv` lines of
  `deployment/FR-256` and `deployment/FR-370`; the stub `systemd-run` and
  `mix` of `loop_host_prepush_test.exs`; Ansible's `blockinfile` and the
  `ansible_processor_vcpus` fact.
- New: two role variables, four env lines, one task file, two `--setenv`
  lines per entry.
- Not reused: `tasks/repo_env.yml` (`deployment/FR-301`). It writes a
  row's own env file and a drop-in for the repository's unit; the loop's
  transient units read `loop.env` instead, so a drop-in would miss them.

## Enforcement

`packages/lagrange_host/test/loop_host_vm_env_test.exs` plays the role
locally with stub binaries and checks the three files and what the
entries pass (`deployment/FR-397/S1` to `S3`). The host reading of task
3.1 checks the converged host.

## Risks

- A test that assumes many schedulers slows at a share of 2. The approved
  change's task 1.1 runs the engine and kernel suites at `+S 2:2` first;
  this change only widens who gets the share.
- A hand line in `loop.env` that sets `GATEHOUSE_SEATS` or `ERL_AFLAGS`
  conflicts with the block. systemd reads the file in order, so the later
  line wins; the role's test S3 pins that hand lines are kept, and the
  converge prints the block so an operator sees the overlap.

## Open Questions

- The top VM of a prepush and of a lane gate stays at 16 schedulers: it
  runs the in-VM static steps of a Lagrange gate, whose CPU share is not
  measured. Options: (a) leave it, children only; (b) the entries set
  `+S` on the top VM, accepting that `testing/FR-1284` then keeps that
  value for every child; (c) a gatehouse setting that bounds the gate VM
  itself without passing the bound to children. Recommendation: (a) now,
  and decide (b) or (c) on task 3.1's reading of the top VMs' CPU.
  Decision (orchestrator for the owner, standing permission 13,
  2026-11-14): (a) now; (b) or (c) after task 3.1.
