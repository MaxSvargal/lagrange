## 1. A pack leaves the node's working directory alone (target: 0 `File.cd!` around a pack)

- [ ] 1.1 Test first: `coding-loop/FR-1641/S1` in `packages/lagrange_loop/test/lagrange/loop/gate_bundle_cwd_test.exs`: two fixture worktrees with different trees, a stub seat mirror, two packs started in two tasks at once, and a probe that reads `File.cwd!/0` while they run. S1 is red on the base when the probe or a stub `git` sleeps inside the pack. Then give Offload's `snapshot`, `base` and `bundle` the directory argument and drop both `File.cd!` calls and the lock (design D1). Verify on 178: `lagrange-lane-gate lagrange precommit-step:affected --commit=SHA` green. Oracle: one `File.cd!` left makes the second bundle hold the first tree. {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/gate/bundle.ex` -- keep `File.cd!` around the pack; S1 finds the probe's directory moved.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/gate_bundle_cwd_test.exs` (`coding-loop/FR-1641/S1`).
  Fault-injection: `packages/gatehouse/priv/mix/gate_slot.exs` -- `bundle` drops its `cd:`; S1 finds A's tree in B's bundle.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/gate_bundle_cwd_test.exs` (`coding-loop/FR-1641/S1`).

## 2. A pack error is named local (target: 0 `is not asked` lines that name a seat)

- [ ] 2.1 First count, in the loop host's gate logs, route lines `is not asked` written by the bundle route; keep the count in the task's verify line. Then write `coding-loop/FR-1642/S1` first in `packages/lagrange_loop/test/lagrange/loop/gate_route_compile_test.exs` (a worktree whose mirror holds no commit of its history, `GATEHOUSE_LOCAL_ONLY` cleared as the FR-764 tests do), red on the base, which names `check-178`. Then map a pack error to the local route map (design D2). Verify as in 1.1. Oracle: a route map with the seat set fails S1. {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/gate.ex` -- the pack error keeps the seat in the route map; S1 finds `seat: check-178`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/gate_route_compile_test.exs` (`coding-loop/FR-1642/S1`).

## 3. Staging and the profile row (target: 0 staging prepush runs that boot Mix over the floor)

- [ ] 3.1 Test first: `coding-loop/FR-1643/S1` in `packages/lagrange_loop/test/lagrange/loop/staging_route_test.exs` with a `:load_reader` over the floor and a stub seat; red on the base, whose grade calls `Gate.check/4` and boots Mix. Then wrap the default grade with `Gate.on_host/2` (design D3). Verify as in 1.1. Oracle: the bare grade fails S1. {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/staging.ex` -- the default grade is the bare `Gate.check/4`; S1 finds a Mix call in the worktree.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/staging_route_test.exs` (`coding-loop/FR-1643/S1`).
- [ ] 3.2 Test first: `deployment/FR-1618/S1` in `packages/lagrange_host/test/loop_host_profile_render_test.exs` (beside its tests), rendering the template for a row with `route_floor: 3` and one without; red on the base, which renders no `route_floor`. Then add the guarded row (design D4). Verify as in 1.1. Oracle: a template that writes `route_floor: ` for a row without it fails S1. {tier: standard}
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/templates/host_profile.exs.j2` -- the guard is dropped; S1 finds an empty `route_floor` in the second profile.
  Caught-by: `packages/lagrange_host/test/loop_host_profile_render_test.exs` (`deployment/FR-1618/S1`).

## 4. Gates

- [ ] 4.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate settle-the-bundle-route-follow-ups --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
