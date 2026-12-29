## Context

A host repository's inventory sets `lagrange_*` variables that the roles of
the pinned Lagrange read. A misspelt name, or a name a change has only
designed, is ignored by Ansible, and the converge reports success.

## Evidence

- Reported by the orchestrator, 2026-11-23: `check-host-178` set
  `lagrange_loop_lane_gate_budget` (cores 26 to 34) and its converge exited
  0.
- MEASURED 2026-11-23 on `origin/main` (`c75688f9c`): `git grep -l
  lagrange_loop_lane_gate_budget` finds one file,
  `openspec/changes/archive/2026-12-29-bound-a-heavy-runs-schedulers-by-its-budget/design.md`,
  at line 67; no file under `packages/lagrange_host` names it.
- MEASURED 2026-11-23 on `origin/main`: the roles under
  `packages/lagrange_host/priv/ansible/roles` name 1018 distinct
  `lagrange_` tokens, 96 of them `lagrange_loop_`; the lane gate's are
  `lagrange_loop_lane_gate`, `_dir`, `_seats` and `_floor`
  (`roles/loop_host/defaults/main.yml:142` to `:151`).
- MEASURED 2026-11-23: the only dynamic variable read in the roles is
  `query('ansible.builtin.varnames', '^axonn_')`
  (`roles/base/tasks/old_names.yml:5`); `hostvars[x].lagrange_wg_*` reads
  in `wireguard` name their variables in full.

## Decisions

### D1. Read names are tokens of the pinned roles (`deployment/FR-555`)

`LagrangeHost.ReadVars.names(dirs)` collects every `\blagrange_[a-z0-9_]+`
token in the files under the roles (`tasks`, `handlers`, `templates`,
`defaults`, `vars`, `meta`, `files`) and the generated playbook of the
revision `LagrangeHost.Source` converges, the same `dirs` the converge
already passes to the allocation check. A token match over-counts (a
comment naming a variable counts as a read); that errs toward passing,
never toward a false refusal.

`LagrangeHost.ReadVars.set(config, root, limit)` reads the inventory's
`all.vars`, group vars and host vars for the limited hosts, with
`host_vars/` and `group_vars/` files beside the inventory, and returns
each top-level `lagrange_` name with its file and line. Variables the
converge itself passes (`-e @FILE` of the fleet, `LagrangeHost.Source`'s
extra vars) are skipped: they are derived, not set by a person.

The check joins the `with` chain at `host.converge.ex:93` to `:100`, after
`LoopPins.check`. A refusal reads:

```
host.converge: lagrange_loop_lane_gate_budget is set in ops/ansible/inventory/host_vars/check-178.yml:12 and no role of lagrange c75688f9c reads it
closest read names: lagrange_loop_lane_gate_seats, lagrange_loop_lane_gate_floor, lagrange_loop_lane_gate_dir
fix: correct the name, remove it, or list it under pending_settings: in ops/host.exs with the change that reads it
```

Closest names are the three read names with the smallest Jaro distance
from `String.jaro_distance/2`.

Rejected: a warning only (the converge on 2026-11-23 printed many lines
and the operator read exit 0); an Ansible assert task (it runs after the
connection and the pinned roles, per host, and cannot see which file set
the name).

### D2. Pending settings (`deployment/FR-556`)

`ops/host.exs` may hold `pending_settings: %{"NAME" => "CHANGE"}`. A
listed unread name prints a warning naming the change and does not
refuse. When CHANGE is not a directory under `openspec/changes/` of the
pinned Lagrange other than `archive/`, the name is refused as in D1, with
the line "CHANGE is archived or unknown in lagrange REV and NAME is still
unread". A listed name that a role now reads prints "NAME is read now;
drop it from pending_settings".

## Risks / Trade-offs

- A host repository with a stale variable today fails its next converge.
  The message names the file, the line and the fix, and
  `pending_settings` keeps a planned name for as long as its change is
  open.
