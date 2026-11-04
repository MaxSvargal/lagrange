## 1. Red base

- [ ] 1.1 Run the base check on each new base head in the watch, rerun failing tests with `Gatehouse.Tests.Repeat` and ask for a quarantine tag on a flake, bisect the recorded heads under the merge lock in a scratch worktree, and revert a loop finish as `runner`, grade it and fast-forward; verify `coding-loop/FR-030/S1`, `S2`, `S3` and `S6`; oracle: bisecting without the rerun reverts S2's good change.
- [ ] 1.2 Return a person-approved change approved with its findings and a rule-approved change as a parked draft, park a second revert, and start a reverted change's next run from the base by reverting the revert; verify `coding-loop/FR-030/S4`, `S5` and `S7`; oracle: rerunning from the change's old branch leaves S7's code missing from the base.

## 2. Cost

- [ ] 2.1 Pause a stream on its median tokens per converged task or its parked share over `cost_window`, a change without `stream:` as its own stream, resumed only by a person; verify `coding-loop/FR-031/S1`, `S2` and `S3`; oracle: reading the window across all streams pauses the other streams S1 still starts.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate revert-a-red-base-and-stop-on-cost --strict`.
