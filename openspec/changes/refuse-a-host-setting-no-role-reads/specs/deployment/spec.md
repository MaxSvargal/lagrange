## ADDED Requirements

### Requirement: `deployment/FR-555` - a converge refuses a `lagrange_` variable that no role reads

Before Ansible runs, `mix host.converge`, with or without `--check` or
`--dry-run`, SHALL list every top-level variable whose name starts with
`lagrange_` that the host repository's inventory, its group vars or its
host vars set for the hosts it converges, and SHALL refuse the converge,
exiting non-zero without running Ansible, when such a name occurs in no
file under the roles or the generated playbook of the Lagrange revision it
converges. The refusal SHALL name the variable, the file and line that set
it, the revision, up to three read names closest to it, and the fix.
Variables the converge derives itself (the fleet's variables file, the
source revision's extra vars) SHALL NOT be checked.

#### Scenario: the budget no role reads {#deployment/FR-555/S1}
- **GIVEN** a host repository whose host vars for `check-178` set `lagrange_loop_lane_gate_budget` at line 12, and roles that read `lagrange_loop_lane_gate_seats` and `lagrange_loop_lane_gate_floor` but not the budget
- **WHEN** `mix host.converge --host check-178` runs
- **THEN** it exits non-zero, Ansible does not run, and the output names `lagrange_loop_lane_gate_budget`, the host vars file at line 12, the revision, and `lagrange_loop_lane_gate_seats` among the closest names

#### Scenario: a name read in a template passes {#deployment/FR-555/S2}
- **GIVEN** a variable `lagrange_loop_x` set in the inventory and named only in a role's template
- **WHEN** `mix host.converge --dry-run` runs
- **THEN** the check passes and the dry run prints its plan

#### Scenario: derived variables are not checked {#deployment/FR-555/S3}
- **GIVEN** a host repository naming a fleet, whose derived variables file sets `lagrange_loop_fleet_peers`, read by no role
- **WHEN** `mix host.converge --check` runs
- **THEN** the unread check reports nothing for `lagrange_loop_fleet_peers`

### Requirement: `deployment/FR-556` - a setting that waits for an open change warns and names it

`ops/host.exs` MAY hold `pending_settings:`, a map from a variable name to
the change that will read it. For a listed name that no role reads, the
converge SHALL print a warning naming the change and SHALL NOT refuse,
while the change is a directory under `openspec/changes/`, outside
`archive/`, in the Lagrange revision it converges. Once the change is
archived or unknown there, the converge SHALL refuse the name as
`deployment/FR-555` does, adding that the change is archived or unknown.

#### Scenario: an open change, a warning {#deployment/FR-556/S1}
- **GIVEN** the repository of `deployment/FR-555/S1` with `pending_settings: %{"lagrange_loop_lane_gate_budget" => "bound-a-heavy-runs-schedulers-by-its-budget"}` and that change open in the revision
- **WHEN** `mix host.converge --dry-run --host check-178` runs
- **THEN** it prints a warning naming the variable and the change, and the dry run prints its plan

#### Scenario: the change archived, the name still unread {#deployment/FR-556/S2}
- **GIVEN** the same setting and a revision where the change is only under `archive/` and no role reads the variable
- **WHEN** `mix host.converge --dry-run --host check-178` runs
- **THEN** it exits non-zero naming the variable and saying the change is archived
