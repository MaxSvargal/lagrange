## Context

The lane gate entry decides a claim's admission once (`refusal`, then detached runs ahead) and either exits 75 or, for
a `--detach` claim, writes an entry in REPO's queue directory and polls `may_claim` until it is admitted or
`LANE_GATE_MAX_QUEUE_S` passes. `--wait` only sets `queue_wait` for an attached heavy claim, which lifts the load
ceiling at the door and moves the load wait into `mix gatehouse.heavy` (`deployment/FR-560`). Lanes were told on
2026-11-27 18:35Z to use `--wait` and never to sleep-loop on 75, which an attached precommit cannot follow.

## Evidence

All lines from `~/lanes/rs203-1127-work/` on 130 (lane rs203-1127, RESHER change 203), the calls of
`ssh gate@178.172.172.255 lagrange-lane-gate resher GATE --wait < BUNDLE`, retried every 150 s with one run in flight.
The logs stamp 130's local time (MSK, UTC+3); UTC in brackets.

1. gate1 (`gate1-f1.log`, bundle F1): 37 tries, 2026-11-27 18:55 to 21:15 MSK (15:55Z to 18:15Z), every one exit 75.
   Last line: `lagrange-lane-gate: 0 idle cores of 64, below the floor of 32 (load 146.88); the host is busy`,
   `exit 75 try 37 21:15:31`. The lane report also names `all 6 lane-gate seats of resher are busy` among them.
2. gate4 (`gate4-tries.log`, `gate4.log`, bundle B): 29 tries, 2026-11-27 23:06 to 2026-11-28 00:18 MSK (20:06Z to
   21:18Z), every one exit 75: 24 `N idle cores of 64, below the floor of 32`, for example `try 1 23:06:40
   lagrange-lane-gate: 0 idle cores of 64, below the floor of 32 (load 86.75); the host is busy`; 4 `all 8 lane-gate
   seats of resher are busy`, first `try 2 23:09:12`; and the last, `exit 75 try 29 00:18:22`: `lagrange-lane-gate: 4
   detached runs of resher are queued for a seat before this one: seat 2: tree ae0a030d8... since
   2026-11-27T20:56:24Z; ...`.
3. The detached runs named in try 29 had queued at 20:56Z to 21:03Z, before gate4 began; each retry of the attached
   claim joined no queue, so it would have stayed behind every later detached run too.

## Goals / Non-Goals

Goals: an attached `--wait` claim waits for its seat in arrival order and stays attached; its wait is bounded and
visible. Non-Goals: the one machine queue of `gates/FR-057`; the floor and ceiling values.

## Decisions

### D1. Reuse the detached queue for an attached `--wait` claim (`deployment/FR-1612`)

The branch at the claim's refusal takes `--wait` as well as `--detach`: the same queue entry, the same `may_claim`
loop and the same expiry. A detached claim prints its id and leaves; an attached one stays in the loop and then runs
on its seat. One queue keeps arrival order between attached and detached claims. Rejected: a second wait loop for
attached claims, which would race the detached queue for the same seat.

### D2. The place line repeats only on change

An attached waiter prints the place line at entry and again at most every 60 s when the place or the reason changed,
so a client sees progress without one line per poll.

### D3. A hang-up while queued removes the entry

The client watch of `deployment/FR-446` already ends an attached entry; its end removes `$mine` like a cancel, so no
dead entry holds the queue.

## Risks / Trade-offs

- An ssh session stays open up to an hour per waiting claim; lanes that today retry would hold one session instead.
- A long queue of attached waiters delays detached runs queued after them, as arrival order intends.
