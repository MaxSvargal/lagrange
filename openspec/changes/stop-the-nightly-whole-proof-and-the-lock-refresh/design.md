## Context

The nightly whole proof and the weekly lock refresh run as user timers of each prepush account (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/green_full.yml`, `tasks/deps_refresh.yml`). On 178 neither finished a run since 2026-12-07 and both held CPU and test VMs while the loops waited (proposal, `## Evidence`).

## Decisions

### D1. The whole proof keeps its service and loses its default timer

`lagrange-green` and `lagrange-green-full.service` stay, because the filler (`deployment/FR-1589`) and a hand start still prove main whole through them, and `lagrange-green-full` records feed `coding-loop/FR-1648`, `testing/FR-1496` and `deployment/FR-1495`. The timer is written only on a set `lagrange_loop_green_full_schedule`; the default is empty, and an empty schedule removes a timer an earlier converge wrote, so the next converge of 178 matches the hand stop.

### D2. The lock refresh is not installed

No timer, no service, no installed helper; a converge removes all three. The script and its scenario test stay in the package until a person's recorded word removes them, since the commit gate refuses a removed test without one.

## Forward review

### Related changes

- `move-green-to-the-tree-a-train-proved` (`deployment/FR-1950`): the mover of green that replaces the nightly proof's move.
- `fill-a-check-hosts-idle-capacity-at-low-weight` (`deployment/FR-1589`): runs the whole proof only when the host is idle.
- `refresh-dependencies-weekly-on-the-loop-host` (`deployment/FR-1498`): its role part (task 1.2) is withdrawn here.
- `prove-green-only-on-the-check-host` (`deployment/FR-1526`): its timer placement is moot while the default schedule is empty.

### Options

Two-way door: setting `lagrange_loop_green_full_schedule` brings the nightly timer back on the next converge.

### Load and time budget

Removes about 1 h CPU per timer per night on 178, plus their test VMs.

### Complexity

One conditional template and one removal task in the role; one removal task for the refresh units.

### Resource bounds

None added.

### Recursion and re-entry

None. A second converge changes nothing.

### Failure and degraded mode

Without the nightly proof green moves by the train (`deployment/FR-1950`); the alert of `coding-loop/FR-1648` still names a green that stays behind main.

### Security and tenancy

No change.

### Public interface

`lagrange_loop_green_full_schedule` defaults to empty; `lagrange_loop_deps_refresh` and `lagrange_loop_deps_refresh_schedule` are gone, read under their old names until 2026-12-31 by `roles/base/vars/old_names.yml`.

### Observability

The host probe's `proof` row says when no nightly timer is linked.

### Second and third step

Delete `lagrange-deps-refresh` and its test on a person's word; archive this change once 178 is converged and lists neither timer.
