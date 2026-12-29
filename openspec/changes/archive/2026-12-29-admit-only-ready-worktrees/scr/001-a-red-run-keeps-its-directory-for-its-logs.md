# SCR-001: coding-loop/FR-692 removes the logs a red run points to

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

Recommended: accept; a red run keeps its `/tmp/gl-*` directory until the 24 hour sweep, a green run removes it at its end.

<!-- Written by the orchestrator, which found the problem in a landing prepush. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-692`
Iterations affected: 1 (lane/ready-1124, task 2.1; train train7b-1124)
Cost to date on this criterion: $0.00

## Current text

> A gate run SHALL remove its `/tmp/gl-*` run directory when it ends, and a sweep SHALL remove such directories older than 24 hours.

## Why the loop cannot satisfy it

A red suite prints "full log at /tmp/gl-<pid>-<n>/<lane>.log" for each failed lane, and the gate verdict, the lane hand-backs and `testing/FR-1025` read those logs after the run. Removing the directory when a red run ends makes every such path dangle. MEASURED 2026-11-24: the land/train7b-1124 prepush on 178.172.172.255 failed in `ops/test/gates/test_warnings_test.exs:123`, `File.read!` of "/tmp/gl-2536170-1858/fixture.log": no such file or directory, alone 3 of 3 (dev2 `~/orch/prepush-train7b-1124.log` line 1537). The test passed on main before `with_run_dir/2` removed the directory on raise.

## Proposed text

> A gate run SHALL remove its `/tmp/gl-*` run directory when it ends green; a red run SHALL keep it, and a sweep SHALL remove such directories older than 24 hours.

## Interim

`with_run_dir/2` removes the directory when its function returns and keeps it when it raises. Task 2.1 stays open until this request is decided.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept as recommended; with_run_dir/2 on main (3f10329501) already keeps a red run's directory, so FR-692 gains the red half and scenario S2, tagged on the existing test.
