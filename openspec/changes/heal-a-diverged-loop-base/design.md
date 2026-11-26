## Context

`Git.fetch_base/2` returns `{:diverged, local, up, ahead, behind, subjects}`
when the local base and its upstream both hold commits the other lacks;
`Watch` turns it into one `diverged` item and goes on reading the local
branch. Every run it starts then takes the local commit as its base.

## Evidence

MEASURED 2026-11-25 about 09:00 UTC on 130.17.17.61, read as dev2 through
`sudo -n -u dev1` (read only), lane loopaudit-1125 report
`~/orch/loopaudit-1125.md`, catalogue rows C1 and C2:

- `git -C ~dev1/loops/lagrange rev-list --left-right --count main...origin/main`
  gave `4 314`; merge base d4469ddae (2026-11-23 11:02 UTC); local-only
  commits 717f32497, 93f942705, eefc67e30, c68b0ae8a, all authored
  `RESHER dev1` with subjects `Bind-drawn-pages-to-the-generated-backend`
  (archive, repair gate, repair finish_gate), 2026-11-23 11:40 to 11:59 UTC.
- `items` row kind `diverged`, addressee orchestrator, open 2463 min at the
  read, never decided.
- The 7 open loops (`loops.outcome is null`) all recorded base
  717f32497 in their `gate_run` events on 2026-11-25; `lagrange.loop log`
  shows `base=717f32497af2...` on run 2a3a63ca started 05:13 UTC.
- A second base sync class: 56 Lagrange and 11 RESHER asks in 7 days were
  "the base main moved and conflicts with branch ..."; 45 of them were
  closed by a hand answer.

## Decisions

### D1 Only the runner's own commits are rebuilt

The loop's runner commits under the loop user's identity with a
`Change:` trailer. A divergence made only of such commits is the loop's
own landing that missed the mirror; rebuilding it on the upstream and
landing it through the land path keeps every gate. Anything else may be a
person's work and goes to a person (FR-883).

### D2 The old tip is kept, never dropped

`refs/loop/diverged/<UTC time>` holds the local tip before the move, so a
wrong heal is one `update-ref` away from undone.

### D3 New runs take the upstream meanwhile

A run started on a diverged local base lands on a base the mirror never
had; starting from the upstream costs nothing and is what the run would
get after the heal.

## Risks / Trade-offs

- A land branch that conflicts stays a person item; the base still moves
  to the upstream so runs stop piling on the stale commit.
