## Why

See design.md, `## Evidence`. On 2026-12-18 at about 12:10Z the RESHER loop on 178 ran 7 of 40 loops, held 28 and left about 45 runs `waiting` until the orchestrator moved them by hand. Each hand step was a class of fault the loop should handle itself (owner 2026-12-18: fix problems systematically, automate, let the loops finish every tail):

1. Decided, never delivered: runs 36609362, 88eea045, a6454b6d, d9e1ad0d, 385ad671, 7886dd04, 3adae86d and 8df0ca99 held an answer recorded hours earlier, their last event `delivery_started` or `delivery_failed` ("ran past the wall bound of 180 minutes", "did not begin its turn within 15 minutes", OOM). A hand `mix lagrange.loop deliver RUN` moved them.
2. 19 orphaned runs whose last event was `slot_returned` waited with nothing to answer; `rule:orphaned` stops after 3 process ends, also when the host ended the process.
3. Harness faults went to the person as escalations: items 545dc33e ("seat test template not building"), aef77d9b ("slot prepare must fetch lagrange 3bd1bf08 into slot deps") and 3aad76e6 ("compile flags a missed alias").
4. Hand-backs `rsred-1218`, `rstails-1218`, `rsstage-1218` waited until the orchestrator merged them.
5. Preflight refused critical change 17 because `finish: [critical:]` named no `mix gatehouse.mutate`, although since 839b7e0645 finish commands run after the landing.
6. 6 `oom_killed` items in 24 h: `lagrange-runs.slice` has `MemoryMax` 47 GiB of 62, and admission counted MemAvailable, not the slice.
7. A push of Lagrange main to GitHub from the Mac was refused by the pre-push hook ("precommit has no recorded pass"), although owner grant 31 (2026-12-15) says GitHub pushes run no checks.

## What Changes

- `coding-loop/FR-10180`: a failed delivery is retried with a backoff; its third counted failure raises one `harness:delivery:RUN` item for the orchestrator.
- `coding-loop/FR-10181`: a run unit the host killed (OOM, signal) orphans its loop as a harness stop, which spends none of the run's resumes.
- `coding-loop/FR-10182`: an escalation that harms no person and names a slot, seat, deps, template or compile cause holds the run on `env:CAUSE`, retried on the next pass, and alerts the orchestrator at the third hold; it never asks the person.
- `coding-loop/FR-10183`: a critical change whose finish names no mutation run starts, with one orchestrator notice.
- `coding-loop/FR-10184`: admission and deliveries take no more slots than the run slice's headroom over a unit's measured use.
- `testing/FR-9183`: the shipped pre-push hook runs no check on a push to a GitHub remote, `main` included.
- Later: the steward lands a hand-back that merges and compiles (task 4.1).

## Capabilities

### Modified Capabilities
- `coding-loop`
- `testing`

## Impact

`packages/lagrange_loop` (`Lagrange.Loop.Delivery`, `Lagrange.Loop.Watch`, `Lagrange.Loop.Reap`, `Lagrange.Loop.Blocked`, `Lagrange.Loop.Runner`, `Lagrange.Loop.Preflight`, `Lagrange.Loop.Limits`), `packages/gatehouse/priv/githooks/pre-push`.
