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

## 4. Closing-note items and follow-ups

- [ ] 4.1 Write `coding-loop/FR-040/S1`, `S2` and `S3` first in `test/lagrange/loop/followup_test.exs` with a scripted coder whose closing note holds items and a scripted reviewer; red until the note and verdict schemas carry items and decisions. Then add the items to the closing note's schema, the items to the reviewer's prompt, the decisions to the verdict's schema, the in-contract test over evidence, contract and diff, and the conversion of `fix` and reasonless in-contract `follow_up` into blocking findings. Verify S1, S2 and S3. Oracle: testing "inside the contract" by the item's text instead of its evidence passes S1 and fails S2, whose item text names no file.
- [ ] 4.2 Write `coding-loop/FR-040/S4` first over a seeded run table, then add the finding's note-item reference and the "closing notes miss what review finds" figure and rule to `status`; verify S4. Oracle: counting a finding as answered when its change's note has any item, instead of the item the finding names, shows none missed when every note holds an item, so each of S4's notes holds one item that no finding names.
- [ ] 4.3 Write `coding-loop/FR-041/S1`, `S2` and `S5` first, then write follow-up drafts and the evidence append in the archive commit as `GATEHOUSE_ACTOR=runner`, the match by named draft and by shared scenario id or test, the FR-035 checks on proposed spec text, the archive commit body, the run table record and the inbox item. Verify S1, S2 and S5. Oracle: matching on the item's text instead of its scenario id or test writes a twin in S2, whose item text differs from the open draft's.
- [ ] 4.4 Write `coding-loop/FR-041/S3` and `S4` first, then add `loop: [followups_max:]` with its default of 10 to the watch's start and plan rules and the inbox count; verify S3 and S4, and that `coding-loop/FR-015/S1` and `coding-loop/FR-017/S1` still pass. Oracle: counting every draft with an `## Evidence` section, instead of the run table's follow-ups, counts a person's draft written in the same layout, so S3's base also holds one such draft and the inbox must still show three.

## 5. Gates

- [ ] 5.1 Run `mix precommit` and `openspec validate start-a-loop-when-a-change-is-approved --strict`.
