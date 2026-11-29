## Context

The slice templates render four role variables (`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:172`
to line 177). `LagrangeHost.Fleet.vars/3` returns `lagrange_fleet` and the rows; the host's row in the fleet file has
`role` `:loop` or `:check` (`packages/lagrange_host/lib/lagrange_host/fleet.ex:11`).

## Decisions

### D1. The kind comes from the fleet, the inventory may set it

`derive/2` adds `role: me.role`; the role default is
`lagrange_loop_host_kind: "{{ (lagrange_fleet | default({})).role | default('loop') }}"`. A host without a fleet file
can set `lagrange_loop_host_kind: check` in its inventory. Any other value fails the play, naming the variable.

### D2. Defaults by kind, inventory wins

Each ceiling default becomes a lookup on the kind, for example
`lagrange_loop_runs_memory_high: "{{ {'loop': '40%', 'check': '65%'}[lagrange_loop_host_kind] }}"`. An inventory value
replaces the lookup as any role default is replaced. Check values: runs 65% and 75% (the orchestrator's measured hand
values of 2026-11-27); `app.slice` 10% and 15%, ten times its 344 MB use on 178, so a stray attended run still fits.

Rejected: a third slice for the check host. The lane gate already starts its units in `lagrange-runs.slice`; a new
slice would need a lane-gate change for no gain.

## Risks

- A loop host mislabelled `check` gives its watch little memory. The fleet file names the role; the hand override is
  the only other source.
