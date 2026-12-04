## Context

The role writes `prepush.slice`, `heavy.slice` and `lagrange-runs.slice` (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/`). The watch starts run and gate units in `lagrange-runs.slice` (`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:266`).

## Evidence

- MEASURED 2026-12-04 on 217: 16 cores, load average 28 to 32 through the day; `mix lagrange.loop status` at 14:40 shows the hold "load:/home/loop/loops/_loop/turns: set by loop: waiting: load 26.9 over 16 cores".
- `packages/lagrange_host/priv/ansible/roles/loop_host/templates/prepush.slice.j2:6` and `packages/lagrange_host/priv/ansible/roles/loop_host/templates/heavy.slice.j2:6`: `CPUWeight=1000`.
- 20 coder turns waited 16,739 s on load in 24 h; loop `dc460ede` waited 2,750 s for one repair turn.

## Decisions

### D1. Weight and cap, not a second host

A cap keeps a quarter of the cores for coders whatever the checks do, on a host with no check seat wired.

### D2. Nice as well as weight

`CPUWeight` orders slices; nice orders processes inside a slice that a run unit started before the move.

## Risks

- Checks run slower under load; with checks off the slot (`check-each-task-commit-off-the-slot`) no slot waits for them.
