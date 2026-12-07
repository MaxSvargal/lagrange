# SCR-001: coding-loop/FR-796 reads a seat run out of database connections as seat output

Status: accepted

Recommended: accept; a check whose output says the database server had no free connections ends `environment: :db_connections` and parks as that machine fault, with no local rerun.

<!-- Written by a lane agent implementing task 4.1, which found the case in a recorded seat log. -->

## Trigger

Signature: gap
Criterion: `coding-loop/FR-796`
Iterations affected: 1 (lane/autoloop-1125-j1, task 4.1)
Cost to date on this criterion: $0.00

## Current text

> When a gate ran on a check seat and its output carries no step line and no summary line after the seat's start line, the check SHALL end `environment: :seat_output`, and the runner SHALL run the same check once on the local host before it judges the turn. Only a second red that names no step SHALL park as `harness`. An output that ends `Can't continue due to errors on dependencies` SHALL end `environment: :slot`.

## Why the loop cannot satisfy it well

MEASURED 2026-11-24 on dev1, `/home/dev1/loops/_loop/gates/db59657d-precommit-9540568.log` (RESHER seat 3 of check-178): the suite stopped with `PostgreSQL connections are not enough for the run: free 0 of 200 (used 197, reserve 3), need 15 - pool 7 and 8 service` and `** (Mix) the suite failed in: test`, with no step line and no summary line. Design D7 names no pattern for it, so it ends `:seat_output` and the runner reruns the whole check on the loop host, which shares no database server with the seat but is itself at a high load; the cause (other runs holding the seat's connections) is the machine's, not the coder's, and is the same class as `:disk` or `:docker`. The rerun is implemented as written; this request does not widen it.

A second recorded case, `8c6f3cf9-precommit-e88d095.log` (`lane-gate: seat 3 of resher ran over its wall time of 3600 s; stopped`), is already the subject of `coding-loop/FR-803` (`judge-a-gate-stopped-at-its-wall-time-by-its-stop`, which depends on this change) and needs no request here. The seat's connection allowance itself is `testing/FR-1525` (`bound-a-gate-runs-connections-by-its-cluster`); it bounds the connections a run holds and does not say how the loop reads a run that found none.

## Proposed text

> ... An output that ends `Can't continue due to errors on dependencies` SHALL end `environment: :slot`. An output that carries the line `PostgreSQL connections are not enough for the run` SHALL end `environment: :db_connections`, read before the seat output rule, and the runner SHALL park it as that machine fault without a local rerun.

## Interim

`Gate.parse/2` reads that output as `:seat_output` and the runner reruns it locally once, as FR-796 says; a second unnamed red parks as `harness`.

## Decision

By: orchestrator (on the owner's behalf, standing grant 13)
Date: 2026-12-03
Rationale: Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: accepted as recommended; a check output carrying `PostgreSQL connections are not enough for the run` ends `environment: :db_connections` and parks as that machine fault with no local rerun, by the patch `lgasks-1203-retry-a-run-parked-on-a-machine-fault.patch`. Reason: the cause is the machine's, and a local rerun on a loaded host only delays the run it cannot fix.
