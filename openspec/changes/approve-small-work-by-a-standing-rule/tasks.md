## 1. Rules

- [ ] 1.1 Add `approval_rules:` to the `openspec:` defaults (paths, `max_lines`, `max_files`, `checks`, `per_day`, `mode`), the cover rule over maintenance drafts, and `approve --by-rule` for the runner with trailers naming the rule and its author; verify `verification/FR-1008/S3` and `verification/FR-1013/S1`, `S2` and `S3`; oracle: checking the rule's paths but not the maintenance shape approves S2's draft.
- [ ] 1.2 Add `mix gatehouse.openspec.rule check` over a diff: paths, size, the hard list, ceilings, the test count, and two `mix gatehouse.mutate` runs compared per touched module, with a test-only diff's modules from `Gatehouse.Tests.Closure`; verify `verification/FR-1014/S1` and `S2`; oracle: comparing the mutation score of the whole product instead of touched modules passes S2.

## 2. Loop

- [ ] 2.1 Approve by rule in the watch as `runner`, record "would approve" in shadow and the person's decision, and run the rule check before the merge lock; verify `coding-loop/FR-018/S1` and `S2` and `coding-loop/FR-028/S1`, `S2` and `S3`; oracle: running the check after the merge lets S3's diff reach the base.
- [ ] 2.2 Add the breakers, the `on_wait` line per approval and verdict, `rules`, `rules resume` refusing an agent actor, and `seen` up to its run; verify `coding-loop/FR-029/S1` to `S4`; oracle: resuming on the next base commit by itself makes S1's rule approve again.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate approve-small-work-by-a-standing-rule --strict`.
