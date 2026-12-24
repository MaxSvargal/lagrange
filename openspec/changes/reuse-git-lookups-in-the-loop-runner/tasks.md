## 1. Measure

- [ ] 1.1 With a counting `git` first on the PATH, run `line_affinity_test.exs` once alone and record the spawn count by subcommand and the wall time in design.md with `MEASURED <date>` and the load. {no-behavior: measurement only} {tier: standard}

## 2. Cache

- [ ] 2.1 Write `coding-loop/FR-414/S1` first in `packages/lagrange_loop/test/lagrange/loop/git_cache_test.exs`; red on the base (five lookups). Then memoise by design D1. Verify it and `worktree_test.exs`. Oracle: a cache keyed by repository root instead of worktree path returns another worktree's index in a second test. {tier: standard}
- [ ] 2.2 After 2.1, write `coding-loop/FR-415/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/snapshot_reuse_test.exs`; S1 red on the base. Then add the key (design D2). Verify them. Oracle: a key of the index mtime alone passes S1 and fails S2. {tier: standard}
- [ ] 2.3 After 2.2, repeat 1.1 and check the target of the Metric. {no-behavior: measurement only} {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate reuse-git-lookups-in-the-loop-runner --strict`. Verify each exits 0. {no-behavior: gate runs} {tier: standard}
