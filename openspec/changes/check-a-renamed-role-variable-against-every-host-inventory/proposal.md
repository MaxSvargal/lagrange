## Why

On 2026-11-27 at 22:47Z the converge of the check host 178 failed with rc 2 at the Lagrange pin `52a94f57d`, after
the host repository `check-host-178` renamed the heavy and light keys of `lagrange_loop_lane_gate_budget` (its commit
`06cb0ee`, reverted by `7bccad6`; design.md `## Evidence`). The pinned role reads that variable by key:
`lagrange@52a94f57d:packages/lagrange_host/priv/ansible/roles/loop_host/templates/prepush.env.j2:10` reads
`lagrange_loop_lane_gate_budget.heavy_weight`, whose default sits at
`lagrange@52a94f57d:packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:147`. An inventory value of a
map variable replaces the whole default, so a renamed key leaves the key the role reads undefined, and Ansible stops in
the middle of the play.

Main has the same shape: `lagrange_loop_lane_gate_max_seconds` is a map default
(`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:150`) read by key in
`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-gate.env.j2:10`. Nothing checks a host inventory
against the keys a role reads before Ansible runs. The approved `refuse-a-host-setting-no-role-reads`
(`deployment/FR-555`) refuses a `lagrange_` variable no role reads, and lists nested keys as a non-goal
(`openspec/changes/refuse-a-host-setting-no-role-reads/proposal.md:44`). The one rename the roles carry today, the old
`axonn_` prefix, is read under its old name until a fixed date
(`packages/lagrange_host/priv/ansible/roles/base/tasks/old_names.yml:5`); no other rename has a fallback.

## What Changes

- **`deployment/FR-1613`: a converge checks every map variable of the inventory against its role default.** Before
  Ansible runs, `mix host.converge` (every mode, `--dry-run` included, which a host repository's CI runs) refuses a
  host whose inventory sets a `lagrange_` variable whose role default is a map with a key the default does not have, or
  without a key the default has, naming the variable, the file and line that set it, the unknown keys and the missing
  keys.
- **`deployment/FR-1614`: a renamed role variable or key is read under its old name for one release.** A rename lists
  `old -> new` with a removal date in `packages/lagrange_host/priv/ansible/roles/base/vars/old_names.yml`; the
  `old_names` tasks set the new name from the old one and name the old one once, as they do for `axonn_`. The
  `role_render` step fails a diff that drops a `lagrange_` name or a map key from a role's defaults without a row there.

## Non-Goals

- Unread top-level variables: `deployment/FR-555`.
- Keys of list rows such as `lagrange_loop_repos`; a role validates a row where it reads it.
- Implementing `lagrange_loop_lane_gate_budget` on main: approved `bound-a-heavy-runs-schedulers-by-its-budget`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-1613` and `deployment/FR-1614`.

## Consumers

- `packages/lagrange_host/priv/ansible/roles`: Lagrange's own host roles, whose map defaults the check reads and whose
  renames get a `base/vars/old_names.yml` row, through `packages/lagrange_host/lib/mix/tasks/host.converge.ex`.
- The check host repository `check-host-178`: its inventory sets `lagrange_` map variables of the pinned roles, and
  its converge at pin 52a94f57d is the rc 2 this change prevents (design.md `## Evidence`).

Cost: one read of the pinned roles' map defaults per converge; a rename in Lagrange adds one row.
Escape hatch: a host repository may list a variable under `pending_settings:` (`deployment/FR-556`) while its change
is open.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Converges that fail inside Ansible on a renamed or missing map key | 1 on 2026-11-27 | 0 |
| Renames of a role name or key without an old-name row | not counted | 0 |

## Impact

- Package `lagrange_host`: the converge's check chain
  (`packages/lagrange_host/lib/mix/tasks/host.converge.ex:164` to `:171`), the `base` role's `old_names` tasks and a new
  vars file, the `role_render` step's rename check.
