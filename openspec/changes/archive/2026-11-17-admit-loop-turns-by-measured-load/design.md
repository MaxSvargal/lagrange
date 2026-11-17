## Context

See proposal.md, Why. Admission today is `TurnSlots.take(dir, limit)`
(`Lagrange.Loop.TurnSlots`) called from `Lagrange.Loop.Accounts`; a free slot
is taken whatever the machine is doing.

## Decisions

- **D1. The load is read once per tick.** Linux reads `/proc/loadavg`; macOS
  runs `sysctl -n vm.loadavg`. The reader is a function in the host profile
  (`Lagrange.Loop.HostProfile`) so a test injects it. The one-minute figure
  is used: it reacts within a tick and 123 against 16 cores needs no smoothing.
- **D2. One turn always runs.** When no slot is taken the check is skipped.
  Otherwise a loaded host that is quiet of turns (load from other work) would
  never start one.
- **D3. The wait is a hold with a reason, not a refusal.** It follows the
  existing hold pattern of `LimitHold`: status shows the reason and the
  figure, nothing is recorded as a failure, and the person is not asked.
- **D4. The proof clause reads the slice.** `systemctl --user is-active` over
  `lagrange-prepush-*` units, or on macOS the heavy-run record; the bound is
  halved while one is active.

## Measurement

MEASURED 2026-11-14, 15:30 to 16:31 UTC, one sample a minute (60 on each
host), read-only: the server (16 cores) over ssh with `/proc/loadavg`,
`top -b -n 1` and `systemd-cgtop -b -n 2 -d 2` over the slices of the
loop user's manager; the workstation (14 cores) with `sysctl -n vm.loadavg`
and `top -l 2`. Conditions: on the server 18 to 19 `lagrange-loop-*` units
and 2 `lagrange-prepush-*` units active in every sample (the loops limited
by hand with `mix lagrange.loop limits --turns 10`); on the workstation an
Axonn `mix prepush` held the heavy-run seat throughout, and this lane's own
`mix precommit` runs and the `lagrange_loop` suite ran in the first 35
minutes.
Per 10 samples (CPU of a slice in percent of one core):

| From | Server load mean | Server load max | Loop units | Server idle | `lagrange.slice` | `prepush.slice` | Workstation load mean | Workstation load max | Workstation idle |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 15:30 | 154 | 167 | 19 | 12% | 917% | 201% | 33.7 | 49.5 | 4% |
| 15:40 | 197 | 330 | 19 | 11% | 678% | 511% | 22.4 | 35.9 | 24% |
| 15:51 | 170 | 185 | 19 | 11% | 914% | 184% | 19.3 | 32.2 | 29% |
| 16:01 | 146 | 169 | 18 | 15% | 941% | 119% | 7.9 | 13.5 | 60% |
| 16:12 | 134 | 154 | 18 | 13% | 958% | 166% | 7.0 | 10.9 | 54% |
| 16:22 | 123 | 136 | 18 | 14% | 975% | 215% | 5.9 | 11.9 | 73% |

Over the hour the server's one-minute load was 115 to 330 (mean 154, 9.6
per core): every sample was over 4 per core, so with the default bound
(2.0 per core, 32; 16 while a proof runs) no new turn would have started
while turns ran. The two proofs together took a mean of 2.3 cores
(0.3 to 12.6) against 9.0 for the loops' slice; the one sample where
`prepush.slice` took 12.6 cores is the load peak of 330. The workstation
ran at 3.6 to 49.5 (mean 16.0), over 2 per core in 12 samples and never
over 4 per core.

## Open question

Does `CPUWeight` on `prepush.slice` (`deployment/FR-294`) not hold under load
because the loop's units sit in sibling slices with equal weight, or because
the proof's children leave the slice? Measure with `systemd-cgtop` during a
proof at load above 60 before changing a weight. This change does not depend
on the answer: it keeps the load from reaching that level.

## Risks

A bound too low delays work on a healthy machine: 2.0 per core is above every
quiet figure in `docs/measurements/2026.md` and well below 7.7 per core, the
server's 2026-11-14 figure.
