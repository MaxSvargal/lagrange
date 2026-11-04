## 1. Rules

- [ ] 1.1 Add `approval_rules:` to `.gatehouse.exs` (paths, `max_lines`, `max_files`, checks, `per_day`, `mode`), the hard list, `approve --by-rule` naming the rule and its last commit, and the status check refusing an agent's diff of the rules; verify `verification/FR-1013/S1`, `S2` and `S3`; oracle: checking the rule's paths but not the hard list approves S2's draft.
- [ ] 1.2 Add `approve --check-rule` over a diff: paths, size, mutation score and test count not lower, ceilings not raised; verify `verification/FR-1014/S1` and `S2`; oracle: comparing the mutation score of the whole product instead of touched modules passes S2.

## 2. Loop

- [ ] 2.1 Approve by rule in the watch after a spec review with no blocking finding, write "would approve" in shadow and record the person's decision, and run the rule check before the merge lock; verify `coding-loop/FR-028/S1`, `S2` and `S3`; oracle: running the check after the merge lets S3's diff reach the base.
- [ ] 2.2 Add the breakers, `rules`, `rules resume` refusing an agent actor, and `seen`; verify `coding-loop/FR-029/S1`, `S2` and `S3`; oracle: resuming on the next base commit by itself makes S1's rule approve again.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate approve-small-work-by-a-standing-rule --strict`.
