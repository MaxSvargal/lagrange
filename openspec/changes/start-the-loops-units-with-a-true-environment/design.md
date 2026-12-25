## Evidence

- From the orchestrator's brief of 2026-12-24, host 178: 12 of 12 RESHER loop runs ended `failed` in phase `boot` and 13 deliveries ended `delivery_failed`, with no critical item.
- `packages/lagrange_loop/lib/lagrange/loop/watch.ex` gave `systemd-run` a bare `--setenv NAME` for every name it passes on. For a name its caller does not have, systemd-run 255 sets the variable to the empty text in the unit. The product's `mix.exs` then read `LAGRANGE_PATH` as a path and looked for the packages under its working directory; an empty `MIX_BUILD_ROOT` is as wrong.
- `packages/gatehouse/lib/gatehouse/heavy_run/queue/runner.ex` builds the same arguments from the names its ticket recorded.

## Decisions

- One helper, `Gatehouse.Child.setenv/2`, builds the arguments for both callers. It is in gatehouse because `lagrange_loop` depends on gatehouse.
- `Lagrange.Env.get/2` gives its default for an empty value and `all/0` leaves empty ones out, so each reader needs no check of its own.
- The scripts of `lagrange_host` pass `--setenv=NAME=value` with the value written out and read it with `${NAME:-}`; they stay as they are.

## Forward review

### Related changes

`heal-the-loops-own-stalls` retries a failed delivery; it does not touch what a unit's environment holds.

### Options

Two-way door: a revert removes it. A check in each product's `mix.exs` would leave every other product and variable broken; leaving out the names with no value mends all of them at the source.

### Load and time budget

None: one read of the environment per name passed on.

### Complexity

One public function and two private ones; no new module.

### Resource bounds

The names passed on are a fixed list or the names a ticket recorded.

### Recursion and re-entry

None.

### Failure and degraded mode

A unit without the variable uses the product's default, as a shell without it does.

### Security and tenancy

No value reaches a command line: a name is passed bare, as before.

### Public interface

New: `Gatehouse.Child.setenv/2`. `Lagrange.Env.get/2` and `all/0` no longer give an empty text.

### Observability

A run that dies in `boot` is recorded as before.

### Second and third step

Tell the orchestrator when runs die in `boot`; make a moved checkout ready before a command reads it.
