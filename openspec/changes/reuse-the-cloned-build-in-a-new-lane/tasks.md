## 1. Reuse the cloned build (`testing/FR-9176`)

- [ ] 1.1 Write `testing/FR-9176/S1` in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_reuse_build_test.exs`, then the manifest rewrite in `Gatehouse.OpenSpec.LaneNew.clone_in/2`. Built on lane `lglanenew-1214`. {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_reuse_build_test.exs,packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_warm_test.exs,packages/gatehouse_openspec/test/gatehouse/open_spec/warm_worktree_test.exs` green (2026-12-14).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex -- skipped the `rebase/3` call in clone_in/2; the hook's githooks step rewrote every `.beam` of the dependency under `deps/`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_reuse_build_test.exs -- "the lane reuses the build of deps/ and compiles the checkout's own code"

## 2. Gates

- [ ] 2.1 Run `mix openspec.check` and one `lagrange-lane-run lagrange precommit --wait 1800`. Verify each exits 0. {no-behavior: gate runs} {tier: gate}
