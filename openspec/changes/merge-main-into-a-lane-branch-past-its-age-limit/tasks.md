## 1. The age limit (`coding-loop/FR-956`)

- [ ] 1.1 Write `coding-loop/FR-956/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_push_age_test.exs` (`async: true`, a fixture repository with a bare remote, commits dated with `GIT_COMMITTER_DATE`); S1 and S2 are red on the base, where the push ignores the distance to `main`. Then add the check and the merge to `Gatehouse.OpenSpec.LanePush.push/2` and to the lander's enqueue, reading `lane: [max_age_h:, max_behind:]` (design D1 to D3). Verify S1 to S3 and `lane_push_test.exs`. Fault-injection: judge only the age; S2's branch is 400 behind but young and must then be queued, failing S2. Second: rebase instead of merge; S1's head then has one parent and must fail. {tokens: 35000} {tier: standard}

## 2. Measure

- [ ] 2.1 {no-behavior: measurement} After 1.1 is on main, read the same `for-each-ref` table and three days of train holds, with the hold's cause, and record them with `MEASURED <date>` in `docs/agents/measurements.md` beside design.md, Evidence. Verify no queued branch is more than 300 commits behind (proposal.md, Metric). {tokens: 8000} {tier: standard}

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate merge-main-into-a-lane-branch-past-its-age-limit --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
