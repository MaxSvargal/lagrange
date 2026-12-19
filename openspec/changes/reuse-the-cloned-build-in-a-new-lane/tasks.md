## 1. Reuse the cloned build (`testing/FR-9176`)

- [x] 1.1 Write `testing/FR-9176/S1` in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_reuse_build_test.exs`, then the manifest rewrite in `Gatehouse.OpenSpec.LaneNew.clone_in/2`. Built on lane `lglanenew-1214`; lgbuild-1219 rebases the checkout's own manifest too, per SCR-001. {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_reuse_build_test.exs,packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_warm_test.exs,packages/gatehouse_openspec/test/gatehouse/open_spec/warm_current_source_test.exs,packages/gatehouse_openspec/test/gatehouse/open_spec/warm_worktree_test.exs` green, 22 tests (2026-12-19); a RESHER lane cloned from a current seed on 178 ran its first `mix compile` in 45 s, compiling no file.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex:364 -- kept the recorded config mtime; a lane's fresh config made Mix compare a config holding a regex and compile `Still` again
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_reuse_build_test.exs:103 -- "the lane compiles only what differs from the checkout and what read its directory", and the copied-seed test at line 121 (also caught dropping `compiled_in/2` at line 358 and the stale mark at line 407)

## 2. Gates

- [ ] 2.1 Run `mix openspec.check` and one `lagrange-lane-run lagrange precommit --wait 1800`. Verify each exits 0. {no-behavior: gate runs} {tier: gate}
