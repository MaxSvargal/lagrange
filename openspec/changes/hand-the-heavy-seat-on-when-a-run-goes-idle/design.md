## Context

The seat admits a run when it holds enough free CPUs and memory; a holder
keeps its whole share until it ends. The holder's lane board already
knows the running and waiting lanes and the idle cores each tick.

## Decisions

- D1. The holder publishes its board state with the seat record each
  tick; the queue reads it, so no new process is needed.
- D2. One guest at most, admitted under the existing load ceiling. A
  guest that is itself heavy keeps its own lanes bounded by that ceiling.
- D3. A holder that returns to more than two lanes (a rerun that fans out)
  keeps running; the guest is not stopped.

## Evidence

tests-research-1126, lagrange report, finding 4 (dev1, 2026-11-25): Axonn
hosting-1125i held the seat from about 2642 s to its end with two lanes
or fewer, `12 idle cores` lines at :3301-3347; Lagrange dwr-1125b started
13:27:07 (:1) and fetched its base 16:11:52 (:24), a wait of 9885 s for a
run of about 4 minutes; pin-1124k waited 3736 s.
