## 1. The primary in the fleet (`deployment/FR-2042`)

- [x] 1.1 Write `deployment/FR-2042/S1` to `S3` in `packages/lagrange_host/test/host_fleet_derive_test.exs`; then let `LagrangeHost.Fleet.read/1` check `primary`, add `primary/1`, order each chain from the primary and derive `name`, `primary` and `targets`. {tokens: 40000}
  Fault-injection: packages/lagrange_host/lib/lagrange_host/fleet.ex -- `chain/2` returns the holders in row order, ignoring `primary`.
  Caught-by: packages/lagrange_host/test/host_fleet_derive_test.exs -- `deployment/FR-2042/S2` (`loop2` forwards nothing).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/host_fleet_derive_test.exs` green.

## 2. The guard on a forward target (`deployment/FR-2043`)

- [x] 2.1 Write `deployment/FR-2043/S1` and `S2` in `packages/lagrange_host/test/loop_host_forward_target_test.exs`; then let the pre-receive hook refuse a push to a mirror holding `lagrange-forward-target` unless its `lagrange-forward` option names a listed host. {tokens: 20000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-msgcheck-pre-receive -- the `grep -qxF` of the listed name dropped, so any `lagrange-forward` option passes.
  Caught-by: packages/lagrange_host/test/loop_host_forward_target_test.exs -- `deployment/FR-2043/S1` (`lagrange-forward=intruder` moves main).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_forward_target_test.exs test/loop_host_msgcheck_hook_test.exs` green.
- [x] 2.2 Write `deployment/FR-2043/S3` and `S4` in `packages/lagrange_host/test/loop_host_forward_target_play_test.exs`; then let `mirrors.yml` write and remove the target file, set `receive.advertisePushOptions` and skip seeding a target, and `post-receive.j2` send `forward_from` as the push option. {tokens: 30000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2 -- the push option left off the forced push.
  Caught-by: packages/lagrange_host/test/loop_host_forward_target_play_test.exs -- `deployment/FR-2043/S4` (the target's main stays unset).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_forward_target_play_test.exs --include local_play` green on a host the role has not converged.

- [x] 2.3 Write `deployment/FR-2047/S1` in `packages/lagrange_host/test/loop_host_forward_target_test.exs` and `S2` in `packages/lagrange_host/test/loop_host_forward_target_play_test.exs`; then let the pre-receive hook arm on a listed option and admit an optionless push until then, `mirrors.yml` remove `lagrange-forward-armed` with the target file, and `post-receive.j2` send again without the option to a mirror that advertises none. {tokens: 20000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-msgcheck-pre-receive -- the armed check dropped, so an optionless push is always refused.
  Caught-by: packages/lagrange_host/test/loop_host_forward_target_test.exs -- `deployment/FR-2047/S1` (an old primary, a new target: push 0 refused).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_forward_target_test.exs` green.

## 3. The switch (`deployment/FR-2044`)

- [x] 3.1 Write `deployment/FR-2044/S1` to `S3` in `packages/lagrange_host/test/host_fleet_primary_test.exs` with scripted transfer and converge; then add `mix host.fleet primary NAME` and the runbook in `packages/lagrange_host/usage-rules/hosts.md`. {tokens: 40000}
  Fault-injection: packages/lagrange_host/lib/mix/tasks/host.fleet.ex -- the fleet written before the transfers.
  Caught-by: packages/lagrange_host/test/host_fleet_primary_test.exs -- `deployment/FR-2044/S2` (the fleet file changed).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/host_fleet_primary_test.exs` green.

## 4. Clients follow the fleet (`deployment/FR-2045`)

- [x] 4.1 Write `deployment/FR-2045/S1` in `packages/lagrange_host/test/host_fleet_converge_test.exs` and `S2` in `packages/lagrange_host/test/loop_host_forward_target_play_test.exs`; then refuse a row's own forward to a fleet host in `LagrangeHost.Fleet.vars/4`, gate `lagrange_trainq_enabled` on `lagrange_fleet.primary` and add `tasks/trainq_off.yml`. {tokens: 20000}
  Fault-injection: packages/lagrange_host/lib/lagrange_host/fleet.ex -- `no_hand_forward/2` returns `:ok`.
  Caught-by: packages/lagrange_host/test/host_fleet_converge_test.exs -- `deployment/FR-2045/S1` (the converge runs).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/host_fleet_converge_test.exs` green.

## 5. Gates and the hosts

- [x] 5.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate declare-the-git-primary-and-guard-its-forward-targets --strict` and the precommit gate. Verify each exits 0. {tokens: 10000}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
- [x] 5.2 {needs: person} {no-behavior: a converge and a switch on real hosts} After landing: in the fleet's host repository converge 178 and 130 on this Lagrange, in either order, then run `mix host.fleet primary check-host-178` (its fleet name) as `usage-rules/hosts.md`, "The git primary of a fleet", says; name `lagrange_trainq_account` in both host repositories. Verify a push from a loop on 178 lands on 178 and reaches 130, and a push to 130's mirror is refused naming 178. {after: 4.1} {tokens: 5000} {no-behavior: moved to verify-finished-changes-on-their-hosts}
