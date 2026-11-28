## Context

`testing/FR-901` sizes one run's lanes from its budget, and the machine's
slots cap every run's lanes together. The budget has a memory bound; the
slots had none, so the cap that binds when runs overlap is the CPU count.

## Evidence

MEASURED on 178, 2026-11-28 04:58Z (brief of lane slotsmem-1128): 64 cores,
62 GB RAM; `lagrange-runs.slice` `memory.high` 43.7 GB. One RESHER
whole-suite run printed "67 items, 43358 s predicted, about 922 s of wall
time on 64 lanes" and "budget: lanes 7 (cpu-bound ...)"; it held 43 test VMs
(59 one-file partitions), 30.6 GB, beside other runs. A RESHER test VM:
VmRSS 0.8 GB, RssAnon 0.53 GB, RssShmem 0.26 GB (JIT code). 64 slots of
0.8 GB are 51 GB against 43.7 GB: swap 6 of 7 GB in use, memory PSI full
avg60 8%. The bridge on 178 is `GATEHOUSE_MACHINE_SLOTS=44` from the
`check-host-178` role.

Code read at d76b8f0e9: `Gatehouse.HeavyRun.machine_slots/0` was the pin,
else `System.schedulers_online/0`; `Gatehouse.Tests.Lanes` divides its pack
by that count and caps its lane pool with it; `Gatehouse.Budget.plan/2`
holds the only memory bound, per run.

## Decisions

### D1 The count, sized once a run

`min(schedulers, max(1, div(available - reserve, cost("lane"))))`,
`available` from `Gatehouse.Budget.available/0` (the least of `MemAvailable`
and the room up the run's control group chain), the reserve of
`Gatehouse.Budget.reserve/1` over the machine's RAM, `cost("lane")` its
`unit:lane` row or the 2 GB fallback. The first call of a run sizes it and
the run keeps it (a `:persistent_term` per inputs reader).

Rejected: sizing again at each slot. The free memory already leaves out the
lanes that run, so the count would shrink with each lane started: at 0.8 GB
a VM and a 2 GB cost, 43.7 GB settles near 13 VMs, a third of what fits.
Rejected: held slots plus what fits now. It counts each other run's lanes
twice in the same way when two runs size at once.

### D2 The span keeps its place

The turn ports of `testing/FR-1094` start past the lane slots. They start
past the pin or the schedulers, as before, not past the memory count, so
two runs that sized different counts agree on every port.

### D3 A short taker waits

A run's count can be stale once other runs grow. A slot taker that finds a
free port reads free memory again; under the reserve, and with another slot
held, it gives the port back and waits, saying so once in a wait note.
With no slot held it starts, as the lane pool always starts one lane.
A pinned count does not wait on memory: the pin is the operator's
escape hatch, and the runner tests that pin their slots on a loaded
check host would otherwise run their fake lanes one at a time (178,
2026-11-28: `machine slots: lane a waits, free memory 5.2 GB is under the
6.3 GB reserve` in `red_stop_test.exs`).

### D4 The cost row is a person's

`ops/baselines/memory.tsv` is a banded ratchet owned by `@maxsvargal`
(`.gatehouse.exs`, `ratchets:`). The lane writes no `unit:lane` row; a
person commit item in the lane report gives the measured value. Until then
the fallback halves the count a 0.8 GB VM would allow.

## Risks / Trade-offs

- A run that sizes while another run holds most of the memory keeps a small
  count for its whole life. It still takes the free ports below its count
  as the other run's lanes end.
- With the fallback cost and no pin, 178 runs 18 VMs at once instead of 43
  to 64: less swap, but CPU left idle until the `unit:lane` row lands.

## Open Questions

- The `unit:lane` value: the RESHER VM of the evidence (820 MB) or a
  Lagrange VM measured on 178. Recommended: the larger of the two, with the
  band of the ratchet.
