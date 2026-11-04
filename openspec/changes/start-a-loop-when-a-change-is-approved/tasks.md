## 1. Watch

- [ ] 1.1 Add `mix lagrange.loop watch` reading the base after a fetch and the change metadata through the dialect, starting one loop per approved change whose dependencies are archived; verify `coding-loop/FR-015/S1`, `S2` and `S3`; oracle: reading `blast_radius` in the start rule leaves S3's change unstarted.
- [ ] 1.2 Hold the locks of `verification/FR-1018` per live loop, cap shared write locks by `critical_writers`, honour `exclusive:`, start in change-id order, obey pause and limits, name each waiting change's lock and holder in `status`, and run `finish: [shape:]` for a change that held a shape lock; verify `coding-loop/FR-016/S1` to `S6`; oracle: checking locks against queued changes instead of live loops starts both of S1's changes.

## 2. Plan

- [ ] 2.1 Add the planner role and the plan flow on `plan/<change>/<run>`, its check failing outside design, tasks and contract, its passed plan landing on the base without an archive; start it from the watch for a draft that is not planned or reads `plan: ready`, and add `plan --note`; verify `coding-loop/FR-017/S1`, `S2` and `S3`; oracle: allowing edits under `specs/` passes S2.
- [ ] 2.2 Add the `approve` MCP tool over `mix gatehouse.openspec.approve --commit`, run every agent session with `GATEHOUSE_ACTOR=agent` and without the MCP server and every loop commit with `GATEHOUSE_ACTOR=runner`; verify `coding-loop/FR-018/S1` and `S2`; oracle: running the planner without `GATEHOUSE_ACTOR` passes S2.

## 3. Idle

- [ ] 3.1 Send the waiting digest through `on_wait` once per base commit and run each `on_idle` command once per base commit in its own worktree of the base within the limits; verify `coding-loop/FR-025/S1`, `S2` and `S6`; oracle: keying the digest on the watch's tick instead of the base commit sends S1's digest three times.
- [ ] 3.2 Add the steward: a `steward: true` `on_idle` entry hands its output to a session that writes maintenance drafts on `minimal_schema`, its check failing on a `specs/` folder or a contract, its drafts landing on the base, held by `steward_open`, `steward_misses` (drafts a person closed) and `steward_tokens`, and add `close`; verify `coding-loop/FR-025/S3`, `S4` and `S5`; oracle: counting misses per watch tick instead of per closed draft never stops S4's steward.

## 4. Spec review

- [ ] 4.1 Add the spec reviewer for each new commit of a planned draft holding specs, except a commit touching only `review.md`: read-only tools, blocking findings on design, tasks or contract to one plan repair run, the rest written to `review.md` by the runner; verify `coding-loop/FR-027/S1` to `S4`; oracle: giving the reviewer only the draft and not the archived specs misses S1.

## 5. Gates

- [ ] 5.1 Run `mix precommit` and `openspec validate start-a-loop-when-a-change-is-approved --strict`.
