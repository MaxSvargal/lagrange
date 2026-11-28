## Context

`mix host.converge` runs a `with` chain of inventory checks before Ansible
(`packages/lagrange_host/lib/mix/tasks/host.converge.ex:164` to `:171`). A role default that is a map, such as
`lagrange_loop_lane_gate_max_seconds` (`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:150`), is
read by key in a template (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-gate.env.j2:10`). Ansible
replaces a map default with the inventory's value as a whole, so an inventory that renames, drops or misspells a key
gives an undefined key in the middle of the play.

## Evidence

1. Reported by the orchestrator, 2026-11-28: the 178 converge at pin `52a94f57d` failed with rc 2 on 2026-11-27 at
   22:47Z. The host repository commit before it, `check-host-178` `06cb0ee`, renamed the heavy and light budget keys of
   `lagrange_loop_lane_gate_budget`; `7bccad6` reverted it. The host repository is not on dev1
   (`/home/dev1/check-host-178` does not exist), so both are cited by sha only.
2. At the pin the role reads the keys by name:
   `lagrange@52a94f57d:packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:147` defines `cores`,
   `heavy_weight` and `light_weight`, and
   `lagrange@52a94f57d:packages/lagrange_host/priv/ansible/roles/loop_host/templates/prepush.env.j2:10` reads
   `lagrange_loop_lane_gate_budget.heavy_weight`. The pin is a commit of the GitHub line, not an ancestor of main
   `d76b8f0e9` (`git merge-base --is-ancestor 52a94f57d d76b8f0e9` exits 1), which holds no
   `lagrange_loop_lane_gate_budget` in a role.
3. The approved `deployment/FR-555` leaves nested keys out
   (`openspec/changes/refuse-a-host-setting-no-role-reads/proposal.md:44`), so it would not have caught this either.
4. The only rename fallback on main is the `axonn_` prefix, read until 2026-12-31
   (`packages/lagrange_host/priv/ansible/roles/base/tasks/old_names.yml:1` to `:16`).

## Decisions

### D1. Keys of map defaults are checked at the converge (`deployment/FR-1613`)

`LagrangeHost.MapKeys.check(config, root, dirs)` reads every `defaults/main.yml` of the pinned roles, keeps the
`lagrange_` variables whose default is a map, and compares their key sets with the inventory values of the hosts the
converge targets. It is one more step of the `with` chain, so `--check` and `--dry-run` run it, and a host repository's
CI that runs `mix host.converge --dry-run` checks every host inventory it holds. Rejected: a check inside Ansible
(`assert` tasks per map), which runs only after the play has started and repeats per role.

### D2. A rename keeps a fallback for one release (`deployment/FR-1614`)

The `axonn_` mapping becomes the first row of a table `roles/base/vars/old_names.yml` of `old`, `new` and `until`
(a dotted `variable.key` for a map key). The `old_names` tasks read the table instead of the one regex. `role_render`
compares the defaults' names and map keys with the base revision and fails when one is gone with no row. Rejected: no
fallback and only D1, which still breaks a host whose repository has not moved when Lagrange renames.

### Recommendation

Both: D1 catches a host repository's own rename (the 2026-11-27 case), D2 covers a rename on the Lagrange side.

## Risks / Trade-offs

- A host that sets a map on purpose with fewer keys now fails; the role default must then mark the key optional, which
  is a named role edit rather than a silent undefined.
