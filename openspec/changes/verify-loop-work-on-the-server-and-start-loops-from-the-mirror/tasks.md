## 1. Remote verification

- [x] 1.1 Add `verify_host` to the host profile and a remote form of the gate runner that returns the output and exit code unchanged. Verify: a test with a stub SSH command asserts the exit code and output pass through, and an unreachable host stops with the fix.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate.ex -- `@ssh_failed 255` became `254`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_remote_test.exs -- "an unreachable host ends the check with the fix and runs nothing here"
- [ ] 1.2 Route a loop agent's `precommit`, `test` and `prepush` through it when the profile names a host. Verify: the stub records the three commands.
  Partial: the run's `precommit` and `prepush` checks route through `verify_host` (`Gate.on_host/2` in the runner; `gate_remote_test.exs` "a profile's verify_host routes the run's gate and finish gate over ssh", caught when the wrap is removed). The coder's own `mix test` runs in its tool shell and is not routed: it needs a decision on how (a `mix` shim on the coder's PATH, or only the runner's checks verify remotely).

## 2. The mirror base

- [x] 2.1 Make lane start fetch the mirror and branch from its tip. Verify: a test with a mirror ahead of the local branch starts the lane at the mirror's tip.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex -- the fetch replaced by `{:ok, base}`
  Caught-by: packages/gatehouse_openspec/test/lane_new_test.exs -- "a lane on the mirror's branch starts at the fetched tip, ahead of the local one"
- [x] 2.2 Refuse a lane base that is a local-only commit unless `--base local` is given. Verify: both cases in a scratch repo.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex -- `held(root, base)` replaced by `{:ok, base}`
  Caught-by: packages/gatehouse_openspec/test/lane_new_test.exs -- "a local-only base is refused and local starts from the checkout's HEAD"

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate verify-loop-work-on-the-server-and-start-loops-from-the-mirror --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
