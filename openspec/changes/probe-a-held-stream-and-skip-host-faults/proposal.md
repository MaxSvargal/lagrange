## Why

On dev1 on 2026-11-16 the stream breaker (`coding-loop/FR-031`) held 26
changes: the Lagrange streams `gates` (share 0.4), `loop` (0.6) and
`runtime` (0.6), and the RESHER streams `core` (1.0) and `V` (1.0). Many of
the parks behind those shares were the host's, not the tasks': the staging
prepush could not run for a missing browser, worktrees were dirty, and the
heavy queue was lost. Nothing lifts a breaker hold but `resume --stream`,
so the loop sat idle until the orchestrator resumed each stream by hand
(design.md, Evidence).

The approved change `hold-work-only-for-its-own-cause-and-say-so` already
drops parks on a dependency, a person or a declared resource from the
window, makes the hold expire after 6 hours and tells the inbox. It still
counts every harness fault and every gate failure of the machine as the
task's own (`coding-loop/FR-442`), and an expiry opens the whole stream at
once. This change builds on it.

## What Changes

- **A held stream is probed with one task (`coding-loop/FR-498`).** After
  a cool-off (`breaker_hold`, default 2 hours, replacing the 6 hours of the
  approved design D8) the watch starts one task run of the held stream and
  nothing else of it. A converged probe lifts the hold and the window
  counts from that lift. An own park keeps the hold and doubles the
  cool-off, at most `breaker_hold_max` (default 24 hours). A probe that the
  host failed keeps the hold and the cool-off unchanged.
- **A fault the platform attributes to the host is not the stream's
  (`coding-loop/FR-499`).** A park or harness fault is recorded with cause
  `host` and a class from the verdict classes (`env`, `load`, `lost`) when
  the platform's own evidence names the host: a gate that ended on the
  environment (`Lagrange.Loop.Gate` environment kinds), a preflight
  refusal (exit 75), a lost heavy-queue run, a worktree restore the tree
  refused, or a host verdict row classified `env`, `load` or `lost`. Such
  an event takes no place in the breaker window. Old events with that
  evidence and no cause are read the same way, and a loop hold whose window
  no longer breaches under this reading is lifted on the next tick.
- **A held stream says why and when (`coding-loop/FR-500`).** `status`,
  `status --json` and the orchestrator brief show, for each breaker hold,
  the share and its ceiling, the last three own park reasons, the count of
  host faults left out, and the time of the next probe or the probe that
  runs.
- `coding-loop/FR-031` and `coding-loop/FR-442` (both as the approved
  change words them) are modified to point at the three requirements.

## Non-Goals

- Any change to the cost half of the breaker (`cost_ceiling`); a stream
  held for cost is probed the same way, and its median is not reread.
- The change-level spend hold (`coding-loop/FR-282`, `change:<id>`). It
  keeps its own lift.
- New verdict classes. The classes are the ones `Lagrange.Loop.VerdictClass`
  already gives the host verdict stream.
- Letting the agent claim a host fault. Only the platform's evidence sets
  cause `host`; an agent's `blocked_on` keeps the vocabulary of
  `coding-loop/FR-442`.
- Repairing the host. A host fault still opens what it opens today (the env
  hold of `coding-loop/FR-355`, the verdict reaction); this change only
  stops it from holding a stream.
- Holds placed by a person or the orchestrator. They are never rejudged or
  probed.

## Risks and decided questions

- The cool-off default (2 hours) and the cap (24 hours) are taken from the
  orchestrator's brief and design D3; they supersede the approved design
  D8 (6 hours, cap 48 hours). Recorded as the first open question for the
  owner, with the pick.
- A turn error of the agent CLI stays a task fault (design D4). It is the
  most common harness fault and the platform cannot tell a crash of the
  session from a fault of the machine.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: MODIFIED `coding-loop/FR-031` and `coding-loop/FR-442`;
  ADDED `coding-loop/FR-498` to `coding-loop/FR-500`.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.StreamCost` (host filter,
  probe state, rejudge, the hold view), `Lagrange.Loop.Watch` (the probe
  start), `Lagrange.Loop.Runner` (cause `host` and `class` on the event,
  the one-task probe run), a new `Lagrange.Loop.HostFault` (the attribution
  rule), `Lagrange.Loop.Config` (`breaker_hold` default,
  `breaker_hold_max`), `Lagrange.Loop.Status` and
  `Lagrange.Loop.Orchestrator` (the hold lines).
- No resource changes: the next probe is the `expires_at` column of
  `Lagrange.Loop.Store.Hold` the approved change adds.
- The `lagrange_loop` README's configuration table and the orchestrator
  skill's loop reference.

## Metric

- Changes held by the breaker on staging: 26 on 2026-11-16. Target: only
  changes of streams whose own parks breach, and none held longer than one
  cool-off past a converged probe.
- Hours a stream stayed held with no probe while the host was idle: target
  0.
