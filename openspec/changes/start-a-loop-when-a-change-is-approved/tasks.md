## 1. Watch

- [ ] 1.1 Add `mix lagrange.loop watch` reading the base after a fetch and the change metadata through the dialect, starting one loop per approved change whose dependencies are archived; verify `coding-loop/FR-015/S1`, `S2` and `S3`; oracle: reading `blast_radius` in the start rule leaves S3's change unstarted.
- [ ] 1.2 Bound the starts by `stream:` and `exclusive:`, order by wave then id, and obey pause and limits; verify `coding-loop/FR-016/S1`, `S2` and `S3`; oracle: checking streams against queued changes instead of live loops starts both of S1's changes.

## 2. Plan

- [ ] 2.1 Add the planner role and the plan flow on `plan/<change>/<run>`, its check failing outside design, tasks and contract, its passed plan reaching the base through the loop's finish; start it from the watch for an unplanned draft or `plan: ready`, and add `plan --note`; verify `coding-loop/FR-017/S1`, `S2` and `S3`; oracle: allowing edits under `specs/` passes S2.
- [ ] 2.2 Add the `approve` MCP tool over `mix gatehouse.openspec.approve`, set `GATEHOUSE_ACTOR=agent` for every agent session, and refuse a status edit in the plan check; verify `coding-loop/FR-018/S1` and `S2`; oracle: running the planner without `GATEHOUSE_ACTOR` passes S2.

## 3. Idle

- [ ] 3.1 Send the waiting digest through `on_wait` once per base commit and run the `on_idle` commands once per base commit within the limits; verify `coding-loop/FR-025/S1` and `S2`; oracle: keying the digest on the watch's tick instead of the base commit sends S1's digest three times.
- [ ] 3.2 Add the steward: a `steward: true` `on_idle` entry hands its findings to a session that writes maintenance drafts with `origin: agent` and no specs or contract, bounded by `steward_open`, `steward_misses` and `steward_tokens`, and add `close`; verify `coding-loop/FR-025/S3`, `S4` and `S5`; oracle: counting misses per watch tick instead of per closed draft never stops S4's steward.

## 4. Spec review

- [ ] 4.1 Add the spec reviewer on each new draft commit with design, tasks and contract: read-only tools, findings stored with the draft, blocking ones on the planner's files to one plan repair run, the rest printed by `approve` and sent in the digest; verify `coding-loop/FR-027/S1`, `S2` and `S3`; oracle: giving the reviewer only the draft and not the archived specs misses S1.

## 5. Gates

- [ ] 5.1 Run `mix precommit` and `openspec validate start-a-loop-when-a-change-is-approved --strict`.
