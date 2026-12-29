## Context

The review of 2026-12-19 (`~/manual/review-1219/gates.md`) found verdicts lost in a drain (D2), the same log classed differently by four modules (D3), a host-dependent VM ceiling (D4), readonly passing where git cannot read the checkout (D7) and precommit passes reused across bases (D9).

## Decisions

- One module, `Lagrange.Loop.Verdict`, owns the class; `GateClass.of/1` only splits a code red into `lint`, `flaky` and `defect`, `HarnessClass.evidence/3` only renders evidence, `Gate` asks it which reds the machine caused.
- Unknown evidence (unread pressure, a red naming no failure) is harness: a harness red costs one rerun, a false code red a repair turn or a culprit search.
- The precommit key is `Gatehouse.Base.inputs/1`, the fork's tree: the diff a precommit judges starts there, so a main that moves without moving the fork keeps the verdict.
- readonly keeps `@{upstream}` and untracked files (Non-Goals of the proposal): the front guard judges an uncommitted turn.

## Forward review

### Related changes

`land-past-reds-the-base-already-has` (`coding-loop/FR-10312`) reads the `base-red` cause `GateClass` now takes from `Verdict`. `attribute-repeat-failures-to-the-base` and `let-a-task-commit-pass-on-reds-its-base-already-has` judge base reds of lanes, not the class of one log.

### Options

Two-way door: each rule is one clause of `Verdict.classify/1`. Folding `Gatehouse.EnvClass` in too was left out: gatehouse cannot call the loop, and `verification/FR-1585` pins a lane's ceiling report.

### Load and time budget

No new process. `Verdicts.record/2` and `fetch/3` of a precommit row run `Gatehouse.Base.inputs/1`, a few git calls, once per call.

### Complexity

Ordered regex rules over one log; the train rule counts failures once.

### Resource bounds

`Verdict.harness?/1` reads the check's log file once, as the run class already did.

### Recursion and re-entry

`Verdict` calls `GateClass.tests/1`, which calls nothing back.

### Failure and degraded mode

A log that cannot be read is empty text: the run is classed by its exit and steps, and with nothing named it is harness, one rerun.

### Security and tenancy

None: gate logs of the loop's own checkouts.

### Public interface

`Lagrange.Loop.Verdict.classify/1`, `harness?/1`, `log/1`; `GateClass.of/1` replaces `classify/1`; `HarnessClass.evidence/3` replaces `classify/3`; `HarnessVerdict.harness?/1` is gone; `Gatehouse.Budget.share/1`; `Gatehouse.Ceiling.ceiling/1` takes a root.

### Observability

The `gate_run` event keeps its `class` and `cause`; the new causes are `oom-137`, `wall-time`, `cold-build` and `pressure-unread`.

### Second and third step

Pass the guard's base as an explicit sha and judge the committed tree (review S1, S3); fold `Gatehouse.EnvClass` once gatehouse exposes the rules.
