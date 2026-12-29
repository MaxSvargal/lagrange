## Why

A loop host row with `checkout: false` is mirror-only on purpose
(`deployment/FR-305`): the role makes the mirror and the `git_insteadof`
rewrites and no clone, setup or loop. The loop probe does not read the
row that way. On 2026-11-23 the `loop_host` converge on `dev1` ended with
`fail dev1:clone:ash_sdui /home/dev1/loops/ash_sdui is not a checkout` and
`warn dev1:unit:ash_sdui lagrange-loop-ash_sdui.service is inactive`, for the
row `ash_sdui` (`checkout: false`) that the owner inventory keeps mirror-only.
Both rows are false alarms: nothing is missing, and a person reading the
converge output hunts for a defect that is not there.

Cause, read on `origin/main`:

1. `packages/lagrange_host/lib/lagrange_host/loop_probe.ex:114` builds the
   specs for every repository row. For each row it emits four specs at
   `packages/lagrange_host/lib/lagrange_host/loop_probe.ex:121` to
   `packages/lagrange_host/lib/lagrange_host/loop_probe.ex:124`: `mirror`,
   `clone`, `skill` and `unit`. It never reads the row's `checkout` key.
2. `packages/lagrange_host/priv/bin/probe-loop.sh:91` treats a `clone` spec
   whose path has no `.git` as `fail ... is not a checkout`
   (`packages/lagrange_host/priv/bin/probe-loop.sh:95`). A mirror-only row
   never has one.
3. `packages/lagrange_host/priv/bin/probe-loop.sh:192` reads the row's loop
   unit, which a mirror-only row never gets, and prints
   `warn ... is inactive` (`packages/lagrange_host/priv/bin/probe-loop.sh:201`).
4. The `skill` spec of the same row is dropped by the script's own
   `[ -d "$path/.git" ] || continue` (`packages/lagrange_host/priv/bin/probe-loop.sh:110`),
   so it prints nothing today, by accident of that guard and not by a rule.
5. The role side already knows the rule: `lagrange_loop_checkout_repos`
   leaves `checkout: false` rows out of the clones
   (`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:10`).
   The probe is the one reader that does not.

The converge prints the probe's rows with `Report.print`, which raises
nothing (`packages/lagrange_host/lib/mix/tasks/host.converge.ex:192`), so the
converge exit status is not changed by the clone row today. `mix host.probe
--loop` ends with `Report.finish`, which does fail on any `fail` row
(`packages/lagrange_host/lib/mix/tasks/host.probe.ex:48`), so the same
false row fails that command.

## Evidence

MEASURED 2026-11-23, `loop_host` converge on `dev1`: the output ended with the
two rows quoted in Why. The inventory row, in the owner inventory of
dev-server-host (`ops/ansible/inventory/group_vars/all/loop.yml`, lines
165 to 172), is `name: ash_sdui`, `branch: main`, `checkout: false`,
`git_insteadof`. Details are in design.md.

## What Changes

- The probe's specs for a row with `checkout: false` are the `mirror` spec
  alone. No `clone`, `skill` or `unit` spec is built for it.
- A row without `checkout`, or with `checkout: true`, is probed as today.
- The converge's probe output and the verdict of `mix host.probe --loop`
  hold no row for a mirror-only repository except its mirror row.

## Non-Goals

- Changing the role, the inventory or `deployment/FR-305`.
- Giving a mirror-only row a loop, a unit or a setup.
- Changing what the converge does with a failing probe row for a row that
  does have a checkout.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `loop-host`: `deployment/FR-566` (added).

## Assumptions

- `Inventory.loop_rows/2` returns every repository row with its `checkout`
  key as the inventory wrote it (a boolean, checked by `deployment/FR-305/S2`).

## Consumers

- Lagrange: its `loop_host` converge and `mix host.probe --loop` on `dev1`,
  where the row `ash_sdui` is the measured case.
  Cost: one filter in `account_specs/2`.
  Escape hatch: none needed; set `checkout: true` on the row to probe it in full.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Probe rows for a mirror-only row | 3 on `dev1` (`clone`, `unit`, and a `skill` spec the script drops), 1 of them `fail` (MEASURED 2026-11-23) | 0 beyond its `mirror` row |
