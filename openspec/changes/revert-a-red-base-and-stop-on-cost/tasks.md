## 1. Red base

- [ ] 1.1 Record each base commit the gate passed on, rerun failing steps once and report a step that passes to the quarantine, bisect under the merge lock, revert a loop merge, grade the revert and fast-forward, and return the change approved with its findings; verify `coding-loop/FR-030/S1`, `S2`, `S3` and `S4`; oracle: bisecting without the rerun reverts S2's good change.

## 2. Cost

- [ ] 2.1 Pause a stream on its median tokens per converged task or its parked share over `cost_window`, resumed only by a person; verify `coding-loop/FR-031/S1` and `S2`; oracle: reading the window across all streams pauses the other streams S1 still starts.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate revert-a-red-base-and-stop-on-cost --strict`.
