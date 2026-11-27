## Context

The knobs are role defaults read by templates and `tasks/lane_gate.yml`
(`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/lane_gate.yml:13`). `tasks/heavy_queue.yml` already reads
`MemTotal` with a `check_mode: false` command (line 45), so a `--check` converge sees facts.

## Decisions

### D1. Facts

`V` = `ansible_processor_vcpus` (else `nproc`), `M` = `MemTotal` in MB (`lagrange_total_mb`), `s` = steal ticks over
all non-idle ticks of two `/proc/stat` readings 10 s apart, 0 when under 5% (the rule of `deployment/FR-538`). Effective
cores `E = max(1, floor(V * (1 - s)))`. Runs memory `R = M` times the runs slice `MemoryHigh` share of the host kind
(`deployment/FR-1588`).

### D2. Derivation

With `N` lane-gate repositories, `P_l` = `lagrange_loop_lane_gate_peak_mb_light`, `P_h` =
`lagrange_loop_lane_gate_peak_mb_heavy` (`deployment/FR-1587`):
- `lagrange_loop_effective_cores` = `E`;
- `lagrange_loop_lane_gate_seats` = clamp(min(E div 6, R div P_l) div N, 2, 8);
- `lagrange_loop_lane_gate_floor` = max(4, E div 8), the fallback when the pressure file is unreadable;
- `lagrange_loop_heavy_runs` = clamp(R div P_h, 1, 4);
- the four slice ceilings: the values of `deployment/FR-1588` for the kind.
For 178 on 2026-11-27 (V 64, M 65536, s 0.34, check kind, N 2): E 42, R 42598, seats 3, floor 5, heavy runs 4. Seats
are generous on purpose: admission by pressure and memory refuses what does not fit.

### D3. Set wins, and is named

A knob with a non-empty inventory value is used as set. The derivation runs in `--check` too and prints, through one
`debug` task, `NAME=VALUE (derived from ...)` or `NAME=VALUE (set)`; `mix host.converge --check` shows the task's
output as it shows every task.

## Risks

- One steal sample at converge is a moment, not a day: the 2026-11-22 sample of
  `count-a-hosts-effective-cores-in-its-load-rules` ranged 22% to 40% over hours. The derived seats are an upper bound and
  the claim-time admission reads pressure, so a low sample costs at most idle seats.
