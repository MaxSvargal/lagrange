## Context

Waits in a test run are deadlines after which the run calls a live process
hung. They are written for an idle machine. Loop gates run on hosts whose
load per core is often 3 to 5 (`MEASURED 2026-11-22`, RESHER
`docs/agents/measurements.md`). Gatehouse already reads the load for
admission (`Gatehouse.HeavyRun.Seat`), but the run inside never learns it.

## Goals / Non-Goals

**Goals:** a live test on a loaded host gets the time it needs; an idle host
keeps today's waits; one place computes the factor; the run log says it.

**Non-Goals:** scaling a performance budget, a `refute_receive_timeout`, a
property's run count, a browser action timeout (Playwright has its own), or
`Lagrange.Test.eventually/2` in `lagrange_engine` (a separate package with no
kit dependency; a follow-up if a product hits it). Lowering the load itself is
the job of admission (`testing/FR-935`, `deployment/FR-527`), not of this
change.

## Decisions

- **D1. Load per logical CPU, the larger of 1 and 5 minutes.** The 1 minute
  average reacts to a burst that starts with the run; the 5 minute one keeps
  a run that starts in a dip from a factor of 1 on a busy host. Logical CPUs
  come from `:logical_processors_available`, not `schedulers_online`: gate
  VMs run with `+S 2:2`, so their scheduler count says nothing of the host.
- **D2. From 1 to 8.** Under 1 the waits would shrink below what the author
  wrote; over 8 a hung test would hold a gate seat for over an hour at the
  180 s RESHER timeout. At factor 8 the host is past every admission ceiling
  the platform sets (`load_per_core` 6.0 on dev1, ceiling 48 on 32 cores on
  178), so a run that still fails there is not a load miss.
- **D3. Read once, kept for the run** in `:persistent_term`. ExUnit reads its
  options once at start, and a repo its config at start; a factor that moved
  during the run would scale the kit's waits apart from them.
- **D4. Defaults scale, given waits stay.** `Within.until/2` and
  `Owner.allow/3` scale only their default; a caller who writes `timeout:`
  chose it, and can call `Load.scale/1` to scale it. `Load.exunit/1` and
  `Load.repo/1` scale the keys they are given, because a product passes them
  exactly to say "these are my waits".
- **D5. No environment override in this change.** A variable that sets the
  factor would let a gate runner pass the factor it admitted the run at, but
  the kit is at its environment-variable ceiling (4), and raising the ceiling
  is a person's call. The factor is the host reading only; an override is a
  follow-up change if the gate runner needs it. The kit's own tests set a
  reading with the `@doc false` `Load.keep/1`.
- **D6. The watchdog ceiling scales too.** Otherwise a 180 s test timeout at
  factor 6 (1 080 s) would pass the 900 s silence ceiling, and the watchdog
  would halt a live run. `allowed_ms/2` already keeps the larger of the two.

## Risks / Trade-offs

- A real hang on a loaded host is reported later, at most 8 times the written
  wait. The run line names the factor, so the delay is visible, and the
  watchdog still bounds the run.
- The reading costs one file read (Linux) or one `sysctl` (macOS) per run.
