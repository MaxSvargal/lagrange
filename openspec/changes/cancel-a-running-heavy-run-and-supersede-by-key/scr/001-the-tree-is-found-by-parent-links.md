# SCR-001: design D2 and D3 promise more than parent links and a runner kill give

Status: accepted

Recommended: accept; state in D2 that the tree is the command pid and its descendants by `ps` parent links, so a process already orphaned before the cancel is not named, and in D3 that the stuck-runner fallback kills the runner pid, which frees the seat because the runner holds it.

## Trigger

Signature: design states what the implementation cannot do
Criterion: `testing/FR-1324`, design D2 and D3
Iterations affected: 1 (lane `warm-worktree`, 2026-11-17, task 1.1)

## Current text

> The tree is the command pid and its descendants, read from `ps -A -o pid=,ppid=` once before the first signal, so a child that is re-parented by its parent's death is still named.

> ... cancel stops the runner pid too, writes `ended` 130 itself and releases the seat record the ticket's token names ...

## Why the text cannot be met

- A `ps` snapshot links each process to its parent. A process whose parent died before the cancel already has parent 1, so it is not reachable from the command pid. Only a child re-parented after the snapshot is still named, because the snapshot predates the death. MEASURED 2026-11-17: a command that starts `(bash -c 'sleep 300 & wait' &)` leaves that `bash` under parent 1 and the walk misses it.
- The alternative, reading each process's environment for the run's `GATEHOUSE_HEAVY_RUN` token, does not work on the Mac: `ps -E` and `ps eww` print no environment for other processes there (MEASURED 2026-11-17, a `FOO_Q=zz9 sleep` was not shown).
- The seat is a loopback port the runner process holds, so killing the runner frees it; the implementation does that and needs no seat record write.

## Fault layer

Design

`testing/FR-1324` says "every process descended from it", which the parent-link walk meets; the design over-claimed.

## Proposed replacement

> The tree is the command pid and its descendants, read from `ps -A -o pid=,ppid=` before the first signal and again before KILL, so a child started during the grace is named too. A process orphaned to parent 1 before the cancel is not a descendant and is not stopped; a command that detaches work on purpose owns its cleanup.

> ... cancel kills the runner pid (the runner holds the seat, so this frees it) and writes `ended` 130 itself.

## Behavior change?

**NO**

The implementation already does this; `testing/FR-1324/S1` to `S5` hold as written.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] contract.yaml (no change)
- [x] specs/testing/spec.md (no change: "descended from it" already says this)
- [x] design.md (D2 and D3 state the above)
- [x] tasks.md (no change)
- [x] tests (unchanged)

## Alternatives considered

- Own process group or session for the command (`setsid`). Rejected: not on the Mac, and a `perl` wrapper adds a dependency.
- Match the environment token. Rejected: the Mac shows no environment.

## Decision

By: person (owner)
Date: 2026-11-17
Rationale: accepted as recommended; the design may not promise to name a process the parent-link walk cannot reach, and the runner kill already frees the seat.
