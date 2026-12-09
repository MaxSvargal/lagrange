## 1. The forward list from the fleet (`deployment/FR-2302`)

- [ ] 1.1 Write `deployment/FR-2302/S1` and `S2` in `packages/lagrange_host/test/loop_host_forward_list_test.exs`; then derive the list in `LagrangeHost.Fleet`, render it in `post-receive.j2` and remove an underived forward in the converge, aloud. {tokens: 40000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2 -- keep a row's old forward URL beside the derived list.
  Caught-by: packages/lagrange_host/test/loop_host_forward_list_test.exs -- `deployment/FR-2302/S1` (a second target appears) and `deployment/FR-2302/S2` (the old target stays).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_forward_list_test.exs` green.

## 2. Claims to the primary (`deployment/FR-2303`)

- [ ] 2.1 Write `deployment/FR-2303/S1` and `S2` in `packages/lagrange_host/test/host_fleet_primary_test.exs`; then derive the `claims` and `ids` remotes from the primary, set them in the converge and name the primary in a target's refusal of such a ref. {after: 1.1} {tokens: 40000}
  Fault-injection: packages/lagrange_host/lib/lagrange_host/fleet.ex -- derive the claim remote from the checkout's `origin`.
  Caught-by: packages/lagrange_host/test/host_fleet_primary_test.exs -- `deployment/FR-2303/S1` (the remote is the CI mirror) and `deployment/FR-2303/S2`.
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/host_fleet_primary_test.exs` green.
- [ ] 2.2 {no-behavior: docs} Record both rules in `packages/lagrange_host/usage-rules/hosts.md`. Verify `git grep -n "refs/claims" -- packages/lagrange_host/usage-rules` finds them. {after: 2.1} {tokens: 4000}

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate declare-every-forward-of-a-mirror-and-send-claims-to-the-primary --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 8000}
