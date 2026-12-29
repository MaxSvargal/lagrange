## 1. Behaviour

- [ ] 1.1 (built on 2026-12-29 by lane lginbox-1229; tick it once the change is approved) `testing/FR-12277/S1` and `S2` in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_reuse_build_test.exs`, then the copy, the manifests and the preparation as the account. {tokens: 40000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/lane_new_reuse_build_test.exs` green.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex -- the copy without `as:`; the manifests put in place by the caller; the session hook run by the caller; the check of the worktree left out
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_reuse_build_test.exs -- "a lane for an account gets its build once, as that account" (the first three) and "a lane its account cannot write is refused before the build is copied" (the last)

## 2. Host

- [ ] 2.1 {no-behavior: a host step} The lane script passes `--account` and drops its own copy; the next lane has no `_build/as-*`. {tokens: 3000} {tier: standard}
