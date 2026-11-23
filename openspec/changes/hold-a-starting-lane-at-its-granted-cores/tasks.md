## 1. Admission (`testing/FR-1492`)

- [ ] 1.1 Write `testing/FR-1492/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/idle_admission_test.exs`. Both are red on the base, which admits all seven lanes in S1. Then count a settling lane at the larger of its use and its granted cores, and size the settle window from the directory's recorded start overhead. Verify S1, S2 and `testing/FR-1305/S1` to `S4`. Oracle: counting the granted cases instead of their cores admits one lane in S1. {tokens: 40000}

## 2. Gates

- [ ] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
