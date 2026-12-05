# SCR-002: coding-loop/FR-606 quotes the hook's compile output, not its refusal

Status: accepted

Recommended: accept; the ask quotes the last lines of the hook's output with the compile lines left out, so it names the step that refused.

<!-- Written by a lane agent that fixed the refusal ask on lane/autoloop-1125-j1. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-606`
Iterations affected: 1 (lane/autoloop-1125-j1, the refusal-ask fix)
Cost to date on this criterion: $0.00

## Current text

> ... park the run with an ask that names the commit, the hook's first lines of output, and the answers `subject: TEXT` and a fix in words ...

## Why the loop cannot satisfy it

A loop task commit runs the plugin's `pre-commit` hook, which runs mix in the worktree. Its output begins with the compile of the dependencies (`==> dep`, `Compiling N files (.ex)`, `Generated dep app`, and multi-line `warning:` blocks such as `Gatehouse.TemplateLock.run/1 is undefined`) and ends with the line that refuses (`unrecorded-faults`, `violations: N`, `environment: disk`, `precommit: 1 failed, 0 skipped: STEP`). The runner on main 61469e52a keeps the first five lines (`packages/lagrange_loop/lib/lagrange/loop/runner.ex`, `refused/5`), and the git error also starts with the command line `git commit -q -F PATH: `, so the ask the orchestrator reads holds only compile noise and the refusing line is cut. Every such ask was answered by reading the run's `verdict` event by hand.

## Proposed text

> ... park the run with an ask that names the commit, the last lines of the hook's output with its compile lines (`==>`, `Compiling`, `Generated`, `warning:` blocks) left out, and the answers `subject: TEXT` and a fix in words ...

## Interim

The runner quotes the last eight lines of the hook's output with the compile lines and the `git commit ...:` prefix left out; the run's `verdict` event keeps the whole output under `reason`, as before. `commit_refused_test.exs` holds the case, tagged `coding-loop/FR-606/S1`.

## Decision

By: orchestrator (on the owner's behalf, standing grant 13)
Date: 2026-12-03
Rationale: Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: accepted as recommended; the ask quotes the last lines of the hook's output with the compile lines left out, and the spec text of `coding-loop/FR-606` changes by the patch `lgasks-1203-fix-five-loop-gaps-found-on-1120.patch`. Reason: the person reading the ask sees the step that refused instead of compile noise.
