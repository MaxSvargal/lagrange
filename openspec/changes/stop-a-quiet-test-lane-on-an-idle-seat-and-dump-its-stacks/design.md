## Context

A lane gate splits the test step into lanes named `test-rN-IofM`, runs them on a seat and waits for all. A lane that deadlocks, or waits on a port nobody answers, prints nothing and uses little CPU; the other lanes finish and the seat idles until its wall.

## Decisions

- **D1. Silence and idle cores together.** Silence alone would stop a long single test on a busy seat; idle cores alone would stop a seat that is simply not full. Both must hold for the whole bound.
- **D2. Dump before the kill.** A hung BEAM answers an RPC from a second node for a deadlock in user code; the dump is taken with a short timeout (20 s) and its failure is written, not retried.
- **D3. The fault name is the contract.** `lane_hung` lets the lane be rerun alone, as a load timeout is.

## Evidence

- `~/lanes/rs08reach-1127.md`, "178 runs": `gate4.log` exit 124, "seat wall 3600 s; statics green; 3 load-only failures passed alone 3 times; lane test-r2-15of16 hung"; `gate7.log` (tip `f1a32ceb5b03`) exit 124, "seat 2 wall 3600 s; statics green; lanes test-r2-8of15 and test-r2-13of15 ran with 26 idle cores and never ended".
- `openspec/changes/bound-every-gate-wait/specs/testing/spec.md` (`testing/FR-1397`): the quiet bound is `hang_minutes`, 30 by default, on no output and no CPU, with no dump.

## Risks / Trade-offs

- [A long single test with no output and idle cores is stopped] -> 10 minutes with half the seat idle is far past any test of the suite; the setting can be raised.
