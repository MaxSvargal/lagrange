## 1. Watch

- [ ] 1.1 Add `mix lagrange.loop watch` reading the base after a fetch and the change metadata through the dialect, starting one loop per approved change whose dependencies are archived; verify `coding-loop/FR-015/S1`, `S2` and `S3`; oracle: reading `blast_radius` in the start rule leaves S3's change unstarted.
- [ ] 1.2 Hold the shape locks of `verification/FR-1025` per live loop, honour `exclusive:`, start in change-id order, obey pause and limits, name each waiting change's lock and holder in `status`, and run `finish: [shape:]` for a change that held a shape lock; verify `coding-loop/FR-016/S1`, `S2`, `S3`, `S5` and `S6`; oracle: checking locks against queued changes instead of live loops starts both of S1's changes.
- [ ] 1.3 Form lines of small changes in one package set within `line_tasks`, run them in one worktree with one `deps` and `_build` on their own branches, cut a dependent's branch from its dependency's, and hold only a parked change and its dependents; verify `coding-loop/FR-038/S1`, `S2` and `S3`; oracle: cutting every branch from the base fails S2, and holding the whole line on a park fails S3.

## 2. Plan

- [ ] 2.1 Add the plan run as a coder run on `plan/<change>/<run>`, its check failing outside design, tasks and contract, its passed plan landing on the base without an archive; start it from the watch for a draft that is not planned or reads `plan: ready`, and add `plan --note`; verify `coding-loop/FR-017/S1`, `S2` and `S3`; oracle: allowing edits under `specs/` passes S2.
- [ ] 2.2 Add the `approve` MCP tool over `mix gatehouse.openspec.approve --commit`, run every agent session with `GATEHOUSE_ACTOR=agent` and without the MCP server and every loop commit with `GATEHOUSE_ACTOR=runner`; verify `coding-loop/FR-018/S1` and `S2`; oracle: running the plan run's coder without `GATEHOUSE_ACTOR` passes S2.

## 3. Idle and roadmap

- [ ] 3.1 Send the waiting digest, the same items as `status`'s inbox, through `on_wait` once per base commit; verify `coding-loop/FR-025/S1` and `S2`; oracle: keying the digest on the watch's tick instead of the base commit sends S1's digest three times.
- [ ] 3.2 Add `mix lagrange.loop roadmap` and its MCP tool over `mix gatehouse.openspec.roadmap --json`; verify `coding-loop/FR-039/S1`; oracle: building the JSON in the loop instead of passing it through diverges from the command's output when a wave changes.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate start-a-loop-when-a-change-is-approved --strict`.
