## Context

Hand steps are `act` events (`by` orchestrator or person). Asks and other
questions are `items` with `closed_at`, `decided_surface` (set when a hand
command closed them) and `reason`. Holds carry `lifted_by`. Loop process
deaths show as `crashed`, `orphaned` and `reaped` events and as
`watch_started` after a gap.

## Evidence

MEASURED 2026-11-25 about 09:00 UTC on 130.17.17.61, read only through
`lagrange-as -n dev1 psql` (`BEGIN READ ONLY`), lane loopaudit-1125, report
`~/orch/loopaudit-1125.md` section "Metrics", over the 7 days before:

- `act` events: 789 (orchestrator answer 310, deploy 105, priority 73,
  resume 61, pause 60; person release 46, run 42, answer 39); longest gap
  8.7 h (11-20 12:53 to 21:32 UTC); median gap 1 min.
- Asks and questions touching the window: 375; closed by a hand command
  256, closed by the loop 36, open 83; 717115 stalled run minutes.
- Park breaker holds (`stream:*`): 23, lifted by orchestrator or person
  22, open 1, lifted by the loop 0.
- Load hold on turns: 5099 min held of 10080.
- `metrics --weeks 1` printed only `2026-W48  wakes per day 0.0 (-)  tokens per wake - (-)`.

## Decisions

### D1 Cause classes by reason text

The classes are the lane's: host load, gate fault, git/base sync, claim,
ask/answer path, token/session limit, spec gap, supervisor/process death,
other. An item's class comes from an ordered list of reason patterns kept
in `Vitals`; an item no pattern matches is `other`, so the share of
`other` shows when the list needs a new pattern.

### D2 Targets are settings

`vitals: [hand_acts_per_day: 2, longest_without_hand_h: 72,
stalled_run_h_per_day: 24, loop_closed_share: 0.9, overload_recover_min:
30, diverged_recover_min: 30, death_recover_min: 15]` in the loop
settings, with these defaults.

## Risks / Trade-offs

- Pattern classes are approximate; the per-class figures guide, the totals
  are exact.
