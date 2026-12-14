## 1. Seats get what the product's host gives it

- [ ] 1.1 A loop repository row's `packages:` are installed on the host by the loop play.
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_seat_packages_test.exs` green, placing `deployment/FR-551/S1`.
- [ ] 1.2 A row with `cgroup: true` starts its seat units with `Delegate=yes` and a leaf for the gate, and sets `cgroup_env` to the delegated subtree.
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_seat_cgroup_test.exs` green, placing `deployment/FR-552/S1`.
- [ ] 1.3 A converge that adds the loop owner to a group restarts the owner's user manager when it is idle, and the read-back checks the manager's groups.
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_owner_group_test.exs` green, placing `deployment/FR-553/S1`.
