## 1. Watch

- [ ] 1.1 Add `mix lagrange.loop watch` reading the base ref after a fetch and the change metadata through the dialect, starting one loop per approved unattended change; verify `coding-loop/FR-015/S1`, `S2` and `S3`; oracle: reading the checkout's `HEAD` instead of the base starts S2's change.
- [ ] 1.2 Skip attended and human-authored changes and list them in `status`, and obey pause and limits; verify `coding-loop/FR-016/S1` and `S2`; oracle: dropping the autonomy check starts S1's change.

## 2. Plan

- [ ] 2.1 Add the planner role and the plan flow on `plan/<change>/<run>`, its check running `openspec validate --strict` and the process gate and failing outside design, tasks and contract; start a plan run from the watch for `plan: ready`; verify `coding-loop/FR-017/S1`, `S2` and `S3`; oracle: allowing edits under `specs/` passes S2.
- [ ] 2.2 Turn an approving answer into one status commit on the plan branch and any other answer into a resume; verify `coding-loop/FR-018/S1`, `S2` and `S3`; oracle: merging the plan branch into the base from the answer changes the base in S1.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate start-a-loop-when-a-change-is-approved --strict`.
