## Context

A seat refuses at a busy host with exit 75 ("waited N s in the heavy
queue on the load; the host is busy",
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:742`).
The pre-gate treats that as a wait, so a busy host delays a pre-gate
and never fails an entry. The seat's own admission by cost and its
`overload` end are `testing/FR-1571` and `testing/FR-1572`; the cheap
list the seat runs is `gates/FR-094`. The pre-gate adds no copy of either.

## Decisions

- D1. A pre-gate result is advice for forming trains. It never removes an
  entry: the train's own gate stays the proof.
- D2. Merge checks are `git merge-tree` on the lander host (seconds, no
  build). The cheap stage and the rehearsal set go to a seat.
- D3. Keyed on (entry head, base head). A base move reruns it, and an
  unchanged pair is never rerun.
- D4. The lander runs at most one pre-gate per repository at a time, so
  lanes keep the rest of the seats. How the host admits it is
  `testing/FR-1571`.

## Evidence

- trainq `events.log` of 2026-11-26 (read with `sudo -n -u dev2 cat`):
  - 10:09:33Z to 10:09:36Z: SPEC-CONFLICT of silence2b-1125, unitfix3-1126 and
    loopsim-1126 in train47 (config.ex, decide.ex, delivery.ex,
    health.ex, orchestrator.ex). 10:12:41Z to 10:13:48Z: CONFLICT of the same
    three in train48 and of hotfix/console2-1125 in train49 (INDEX.tsv,
    obligations.lock, platform spec.md, orchestrator SKILL.md). These
    entries were queued hours before. A queue-time merge-tree would have
    named them then.
  - BISECT train49 at 10:18:53Z (cheap openspec.check red after 269.5 s), train52 at 11:10:40Z,
    train56 at 12:59:47Z, train57 at 13:28:55Z. HELD-RED train46 at 10:12:38Z (rehearsal.txt
    of two changes), train51 at 10:45:17Z (warmseed-1126, cheap openspec.check red),
    train58 at 14:06:11Z (livefix8-1126, alone=2). Train59 formed at 14:06:14Z, waiting=18.
  - Each CHEAP-OK took 47 to 399 s on 178. The same cheap stage at
    queue time would have run while no train flew.
- The bridge run of 09:21Z named in the brief (6 conflicts) was not found
  in `~/lanes` or the trainq reports. The conflict lines above are the
  ones the log holds.

## Risks

- Seat load: one pre-gate per repository at a time (D4), admitted by cost (`testing/FR-1571`).
