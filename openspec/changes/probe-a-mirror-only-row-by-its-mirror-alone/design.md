## Context

`mix host.probe --loop` and the end of `mix host.converge` read a loop host
with one script and a spec list built from the inventory rows. The role
already skips a `checkout: false` row for clones; the spec list does not.

## Goals / Non-Goals

Goals: a mirror-only row is probed by its mirror alone. Non-Goals: the
proposal's list.

## Evidence

MEASURED 2026-11-23, on `dev1` (130.17.17.61): the `loop_host` converge ended
with

```
fail dev1:clone:ash_sdui /home/dev1/loops/ash_sdui is not a checkout
warn dev1:unit:ash_sdui lagrange-loop-ash_sdui.service is inactive
```

MEASURED 2026-11-23, owner inventory in dev-server-host,
`ops/ansible/inventory/group_vars/all/loop.yml` lines 165 to 172: the row
`name: ash_sdui`, `branch: main`, `checkout: false`, `git_insteadof`.

MEASURED 2026-11-23, `origin/main` read in a worktree: the emitter is
`packages/lagrange_host/lib/lagrange_host/loop_probe.ex:124`, which builds
`mirror`, `clone`, `skill` and `unit` for each row with no `checkout` read;
the clone case is `packages/lagrange_host/priv/bin/probe-loop.sh:91`.

## Decisions

### D1. Filter the rows in `account_specs/2`, not in the script

`account_specs/2` already holds the row. Filtering there keeps the script a
plain reader of its specs and keeps one rule in one place, beside the role's
own `lagrange_loop_checkout_repos`. A `checkout` that is absent is true, as in
`deployment/FR-305`. Rejected: a `mirror-only` marker in the spec for the
script to read (a second encoding of the same fact), and downgrading the
clone `fail` to `warn` (the row would still print a false line).
