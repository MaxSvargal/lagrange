## ADDED Requirements

### Requirement: `deployment/FR-1613` - a converge checks each map variable of the inventory against its role default

Before Ansible runs, `mix host.converge`, in every mode including `--check` and
`--dry-run`, SHALL read every `lagrange_` variable whose default in a role of
the pinned Lagrange is a map, and SHALL refuse when the inventory value of such
a variable for a targeted host has a key the default does not have or lacks a
key the default has. The refusal SHALL name the variable, the inventory file and
line that set it, the unknown keys, the missing keys and, for an unknown key,
the closest key of the default. Ansible SHALL NOT run.

#### Scenario: a renamed map key is refused before Ansible {#deployment/FR-1613/S1}
- **GIVEN** a host repository whose host vars set `lagrange_loop_lane_gate_max_seconds` with keys `precommit` and `heavy_s`, and a roles tree whose default has `precommit` and `heavy`
- **WHEN** `mix host.converge --dry-run` runs
- **THEN** it exits non-zero, the runner stub records no `ansible-playbook` call, and the output names the variable, the host vars file and line, `heavy_s` as unknown, `heavy` as missing and closest

#### Scenario: a matching map passes {#deployment/FR-1613/S2}
- **GIVEN** the repository of S1 with keys `precommit` and `heavy`
- **WHEN** `mix host.converge --dry-run` runs
- **THEN** the map check passes and the converge goes on to Ansible

### Requirement: `deployment/FR-1614` - a renamed role variable or map key is read under its old name for one release

A rename of a `lagrange_` role variable or of a key of a map default SHALL add a
row `old`, `new`, `until` to
`packages/lagrange_host/priv/ansible/roles/base/vars/old_names.yml`, `until` at
most one release ahead. Until that date the `base` role SHALL set the new name
from an inventory that sets the old one and name the old one once in the play's
output. The `role_render` step SHALL fail a diff that removes a `lagrange_` name
or a map key from a role's defaults with no row for it.

#### Scenario: an old key still converges {#deployment/FR-1614/S1}
- **GIVEN** a table row `lagrange_loop_lane_gate_max_seconds.heavy_s -> lagrange_loop_lane_gate_max_seconds.heavy` with a future `until`, and an inventory that sets `heavy_s`
- **WHEN** the `loop_host` role renders `lane-gate.env.j2`
- **THEN** `LANE_GATE_MAX_S_HEAVY` holds the inventory's `heavy_s` value and the output names the old key once

#### Scenario: a rename without a row is refused {#deployment/FR-1614/S2}
- **GIVEN** a diff that renames the `heavy` key of a role default and adds no table row
- **WHEN** `role_render` runs
- **THEN** it fails naming the removed key and the table file
