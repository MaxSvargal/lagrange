## 1. The lane pool's load hold

- [x] 1.1 Write `testing/FR-2076/S1` and `S2` in `packages/gatehouse/test/gatehouse/tests/load_ceiling_admission_test.exs`, S1 red on the base. Then add `load_hold:` and `load_since` to `slot_pool/1` by design D1. Verify the file. Oracle: a pool that never clears `load_since` admits S1's third lane at once and fails it. {tokens: 30000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- an admission past the hold does not clear `load_since`
  Caught-by: packages/gatehouse/test/gatehouse/tests/load_ceiling_admission_test.exs -- "a lane held past the bound starts, the next waits again"

## 2. The loop host

- [x] 2.1 Set `CPUWeight=100` and `IOWeight=100` in `heavy.slice.j2` and `prepush.slice.j2`, and the comments that name the old weights; update `deployment/FR-294/S1` in `loop_host_prepush_test.exs`. Verify the FR-294 tests. {tokens: 15000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/prepush.slice.j2 -- `CPUWeight=200` instead of 100
  Caught-by: packages/lagrange_host/test/loop_host_prepush_marked_test.exs -- "S1 the converge weighs the proof slice evenly with app.slice, and settles"
- [x] 2.2 Write `deployment/FR-2306/S1` in `loop_host_prepush_test.exs`, then write `~/.config/environment.d/62-lagrange-busy-wait.conf` from `slices.yml`, reloading the user manager on change. Verify S1. {tokens: 15000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/slices.yml -- the environment.d line writes `+sbwtdio short` instead of `+sbwtdio none`
  Caught-by: packages/lagrange_host/test/loop_host_prepush_marked_test.exs -- "S1 the converge turns busy-wait off for the user manager's units, and settles"

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} `mix precommit` and `mix openspec.check` green.
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
