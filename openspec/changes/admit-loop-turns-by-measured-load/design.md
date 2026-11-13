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
