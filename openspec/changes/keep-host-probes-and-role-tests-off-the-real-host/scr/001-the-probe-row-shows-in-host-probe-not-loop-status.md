# SCR-001: task 1.2 asks `mix lagrange.loop status` for a row only `mix host.probe --loop` prints

Status: accepted

Recommended: accept option A; task 1.2 verifies the failing `proof` row through `mix host.probe --loop`, the command that runs `LagrangeHost.LoopProbe`, and its exit status 1.

<!-- Written by lane simfix-1125 while building task 1.2. -->

## Trigger

Signature: contradiction
Criterion: task 1.2 and "What Changes" of this change
Iterations affected: 1 (lane/simfix-1125, task 1.2)
Cost to date on this criterion: $0.00

## Current text

> The loop host probe (`LagrangeHost.LoopProbe`, shown by `mix lagrange.loop status`) adds a row per prepush mirror

> 1.2 Make `mix lagrange.loop status` show a failing row. Verify with a status test over the same fixture (a `lagrange-green-full.service` naming another mirror) that the `fail` row is printed and the exit code is the one a failing probe row gives elsewhere.

## Why the loop cannot satisfy it

`mix lagrange.loop status` does not run or show the loop probe. MEASURED 2026-11-25 on lane simfix-1125 at origin/main 61469e52a: `LagrangeHost.LoopProbe` is called only from `packages/lagrange_host/lib/mix/tasks/host.probe.ex:43` (`--loop`) and `packages/lagrange_host/lib/mix/tasks/host.converge.ex`; no file of `packages/lagrange_loop/lib` names it or any probe row, and `lagrange_loop` does not depend on `lagrange_host`. A failing probe row already gives its exit status where the probe is shown: `LagrangeHost.Report.finish/4` raises with `exit_status: 1` on any `fail` item (`packages/lagrange_host/lib/lagrange_host/report.ex:110`). Showing the row in `mix lagrange.loop status` needs new behaviour in `lagrange_loop`, which this change does not design.

## Proposed text

Option A (recommended):

> 1.2 Verify with a `mix host.probe --loop` test over the same fixture (a `lagrange-green-full.service` naming another mirror) that the `fail` row is printed and the task exits 1, as a failing probe row does elsewhere.

and in "What Changes": "The loop host probe (`LagrangeHost.LoopProbe`, shown by `mix host.probe --loop` and at the end of `mix host.converge`)".

Option B: a draft change in which `mix lagrange.loop status` reads the account's own user units on the loop host (`systemctl --user show`), without `lagrange_host`, and prints the same row.

## Interim

Task 1.1 is built (`proof` row, `packages/lagrange_host/priv/bin/probe-loop.sh`). Task 1.2 stays open until this request is decided.

## Decision

By: person
Date: 2026-11-25
Rationale: accept option A; the probe row is shown where the probe runs.
