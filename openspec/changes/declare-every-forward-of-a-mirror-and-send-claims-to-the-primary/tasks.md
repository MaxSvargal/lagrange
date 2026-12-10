## 1. The forward list from the fleet (`deployment/FR-2302`)

- [x] 1.1 Write `deployment/FR-2302/S1` and `S2` in `packages/lagrange_host/test/loop_host_forward_list_test.exs`; then derive the list in `LagrangeHost.Fleet`, render it in `post-receive.j2` and remove an underived forward in the converge, aloud. {tokens: 40000}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_forward_list_test.exs` green.
  Verified: `mix test --include local_play test/loop_host_forward_list_test.exs` 2/2 passed (`:local_play`; a plain run excludes the tag); red on the base 0/2. `Fleet.forward_rows/2` gives a fleet product's row the fleet's next holder and nothing else (the template renders the row's forward, so the derived list reaches it with no second source); the mirror tasks read each hook's targets before and after rendering and print `mirror NAME: forwards to ...` and `mirror NAME: forward to URL removed`. FR-1529/S3 conflicts: SCR-001.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/fleet.ex -- `forward_rows/2` keeping a row's own forward URL instead of the derived one (the row's old URL reaches the template); packages/lagrange_host/priv/ansible/roles/loop_host/tasks/mirrors.yml -- the removed list computed from `[]` instead of the hook read before.
  Caught-by: packages/lagrange_host/test/loop_host_forward_list_test.exs -- `deployment/FR-2302/S1` "the primary forwards to the next holder of the fleet and to no other host even with an own row URL", red (1/2); `deployment/FR-2302/S2` "a forward the fleet does not name is removed from the hook and the converge names it", red (1/2).

## 2. Claims to the primary (`deployment/FR-2303`)

- [ ] 2.1 Write `deployment/FR-2303/S1` and `S2` in `packages/lagrange_host/test/host_fleet_primary_test.exs`; then derive the `claims` and `ids` remotes from the primary, set them in the converge and name the primary in a target's refusal of such a ref. {after: 1.1} {tokens: 40000}
  Fault-injection: packages/lagrange_host/lib/lagrange_host/fleet.ex -- derive the claim remote from the checkout's `origin`.
  Caught-by: packages/lagrange_host/test/host_fleet_primary_test.exs -- `deployment/FR-2303/S1` (the remote is the CI mirror) and `deployment/FR-2303/S2`.
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/host_fleet_primary_test.exs` green.
- [ ] 2.2 {no-behavior: docs} Record both rules in `packages/lagrange_host/usage-rules/hosts.md`. Verify `git grep -n "refs/claims" -- packages/lagrange_host/usage-rules` finds them. {after: 2.1} {tokens: 4000}

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate declare-every-forward-of-a-mirror-and-send-claims-to-the-primary --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 8000}
