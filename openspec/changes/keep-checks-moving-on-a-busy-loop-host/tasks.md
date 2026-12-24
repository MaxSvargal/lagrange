## 1. The lane pool's load hold

- [ ] 1.1 Write `testing/FR-2076/S1` and `S2` in `packages/gatehouse/test/gatehouse/tests/load_ceiling_admission_test.exs`, S1 red on the base. Then add `load_hold:` and `load_since` to `slot_pool/1` by design D1. Verify the file. Oracle: a pool that never clears `load_since` admits S1's third lane at once and fails it. {tokens: 30000} {tier: standard}

## 2. The loop host

- [ ] 2.1 Set `CPUWeight=100` and `IOWeight=100` in `heavy.slice.j2` and `prepush.slice.j2`, and the comments that name the old weights; update `deployment/FR-294/S1` in `loop_host_prepush_test.exs`. Verify the FR-294 tests. {tokens: 15000} {tier: standard}
- [ ] 2.2 Write `deployment/FR-2306/S1` in `loop_host_prepush_test.exs`, then write `~/.config/environment.d/62-lagrange-busy-wait.conf` from `slices.yml`, reloading the user manager on change. Verify S1. {tokens: 15000} {tier: standard}

## 3. Gates

- [ ] 3.1 `mix precommit` and `mix openspec.check` green.
