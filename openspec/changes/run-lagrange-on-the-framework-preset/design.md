## Context

`Gatehouse.Preset.steps/3` knows one preset, `:product`: 14 precommit
steps, prepush adding `connection`, `sobelow`, `deps.audit` and
`test.affected`, and `openspec_check` taking each extension's `checks/0`
(`packages/gatehouse/lib/gatehouse/preset.ex:5-34`). Any other name
raises. Lagrange's `./.gatehouse.exs:2` sets `gates: Ops.Gates`, a module
gate that builds its own lists (`ops/lib/gates.ex:155-240`). The kernel
of `rebuild-the-gates-on-one-check-kernel` makes every step a check with
its own metadata, and the ladder of
`give-every-repository-one-gate-ladder-and-lane-worker` makes a rung a
declaration. This change composes those two into one preset the
framework itself runs.

## Goals / Non-Goals

**Goals:**

- One step set, dogfooded: the framework runs the product preset plus
  checks only a framework needs.
- One OpenSpec list for every repository.
- Every writer writes the preset.
- One skip and level mechanism for every gate shape.

**Non-Goals:**

- Moving a product onto the preset (each product's own change).
- Changing a check's logic, inputs or metadata (the kernel change).

## Decisions

### D1 - `:framework` is a preset clause, not a second catalogue

`Gatehouse.Preset.steps(:framework, rung, extensions)` returns
`steps(:product, rung, extensions)` less its declared inapplicable steps
(`tier`: a framework module is never foreign to it; `connection`: a
framework sets no product config), plus `Gatehouse.Pack.Framework.checks/0`,
plus each pack in `packs:`. `Gatehouse.Pack.Framework` holds the checks
any multi-package framework repository needs and Gatehouse already ships:
the per-package API snapshot (`mix gatehouse.api`, replacing `graph`).
The compile-alone check (`ops/lib/gates/runs.ex:228`) stays in
`Ops.Gates.Pack` until a second framework repository needs it. Alternative rejected: let Lagrange
keep a module gate and only share step builders, which is today's state
and the drift F1 found.

Enforcement: `test/gatehouse/preset_framework_test.exs` (S1 to S4); the
id collision is a registry error at resolve time, before the first step.

### D2 - A pack is one callback, and `replaces:` is check metadata

`Gatehouse.Pack` is a behaviour with `checks/0`. A pack check that
stands in for a product step says so in its own metadata,
`replaces: {:graph, "reason"}`; `Gatehouse.Preset` drops the replaced
step and the table prints the pair. This deletes `@preset_skips`
(`ops/lib/gates.ex:87-93`): `test_integrity` and `test.affected` become
`replaces:` on the Lagrange checks that already run them, and `graph`,
`tier` and `connection` go through D1. Alternative rejected: a
`skip:` entry per replaced step, which would need an `until:` for a
permanent fact.

Enforcement: S2 of `testing/FR-1366`; the table test reads the pair.

### D3 - One OpenSpec list: the extension's

`Gatehouse.OpenSpec.checks/0` gains `Lessons`, `Citations` and
`ForwardReview`, each at the level it has in Lagrange today. A check
that reads a file a product does not have finds nothing there, as
`Freeze` does. The hand list in `ops/lib/gates.ex:241-402` goes;
Lagrange's `evidence` and `bookkeeping.*` checks move into
`Ops.Gates.Pack` as its `openspec_check` checks, after the extension's.
A list test enumerates the modules under `lib/gatehouse/open_spec/`
that implement `Gatehouse.Check` and fails on one not in `checks/0`.
Alternative rejected: a framework OpenSpec pack holding the three, which
keeps two lists and the question of which one a product runs.

Enforcement: `test/gatehouse/open_spec/checks_list_test.exs` (S1 to S3).

### D4 - The writers render one template

`lagrange_gen.install` renders `priv/base/.gatehouse.exs` instead of its
`@gatehouse_exs` copy (`lib/mix/tasks/lagrange_gen.install.ex:31-46`),
and the generator's checks (`TestHygiene`, `RestatedDeps`,
`Encapsulated`) become `LagrangeGen.Checks`, a pack. `gatehouse.install`
(`lib/mix/tasks/gatehouse.install.ex:82-85`) and `lagrange_kernel.install`
write `gates: [preset: :product]`. A preset step a fresh product cannot
pass is fixed in the step or the template, never skipped in the written
file, since a written skip would need an owner and an end.

Enforcement: the install tests in each package (S1 to S3) and a
generated-product test running `mix precommit` (S4).

### D5 - Skips and levels are read once, for every gate shape

`Gatehouse.Gates.skips/1` today reads only a keyword `gates:`
(`lib/gatehouse/gates.ex:818-836`). It moves to the resolved settings,
so a module gate reads the same `skip:` and `level:` entries. The
`prompt_names` report branch (`ops/lib/gates.ex:523-531`) becomes a
`level:` entry with an owner and an end. `LAGRANGE_CANARY` is marked in
the settings schema as a retired skip switch, so setting it stops the
run naming `skip: [canary: ...]`; `ops/lib/canary.ex:110-122` loses its
branch. Alternative rejected: keep the variable as a person's quick
switch, which is the fourth encoding F18 found.

Enforcement: `test/gatehouse/gates_skip_level_test.exs` (S1 to S3).

## Reuse record

Checked and reused: `Gatehouse.Preset` (one more clause),
`Gatehouse.Steps.step/1` (the product steps Lagrange redefined),
`Gatehouse.OpenSpec.checks/0` (the one list), the kernel's
`Gatehouse.Check` metadata (`replaces:` sits beside `inputs:` and
`level:`), `Gatehouse.Table` (prints the replaced pairs), the settings
schema of `declare-gatehouse-settings-in-one-schema` (validates `packs:`
and marks retired variables), `Gatehouse.Bookkeeping` expiry through
`verification/FR-1317`. Checked and not reused: `Gatehouse.Steps.defaults/1`
(the third step set the installer writes; it goes), `Ops.Gates.fan_out`
(deleted by the kernel amendment).

## Risks / Trade-offs

- [The move changes which steps Lagrange runs] -> task 2.1 compares the
  step set before and after and lists each difference with its reason.
- [Products start running `Lessons`, `Citations` and `ForwardReview`] ->
  each runs at its current level; one that blocks on a product's files
  for a reason a product cannot meet is a finding against that check.
- [A retired variable stops a person's run] -> the message names the
  exact `skip:` entry to write.

## Forward review

### Related changes

- Supersedes task 6.1 of `ship-a-product-gate-preset` and
  `write-the-product-preset-into-the-scaffold`; takes the preset bullet
  of `run-fewer-quieter-gates-within-a-budget`.
- Depends on `rebuild-the-gates-on-one-check-kernel` (checks, levels,
  skips) and `give-every-repository-one-gate-ladder-and-lane-worker`
  (rungs).
- `generate-a-product-that-boots-from-its-declaration` writes products
  too; it calls `lagrange_gen.install`, so it takes D4 unchanged.

### Options

One-way door: the preset names and the `packs:` key are public settings
products write.

Criteria, in order: one step set; no second catalogue; a product can
still opt out of a step.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| A. `:framework` clause plus packs (reuse `Gatehouse.Preset`) | one clause, one behaviour | one pack per repository | a pack grows into a catalogue | ~300 |
| B. Lagrange keeps `Ops.Gates`, shares builders | none | two sets drift | F1 stays | 0 |
| C. Products run `Ops.Gates` | move 942 lines into a package | every product runs framework checks | framework vocabulary in products | ~900 |
| Choice | A | | | |

Switch if: a second framework repository needs checks that are not in
`Gatehouse.Pack.Framework` and not repository-specific.

### Load and time budget

Resolving a preset is a list build at start, under a millisecond for
about 40 steps. Lagrange's precommit wall time changes only by the steps
that differ; task 2.1 records both runs as `MEASURED`.

### Complexity

O(steps plus pack checks), about 40 today.

### Resource bounds

No processes, files or connections beyond what the checks already start.

### Recursion and re-entry

A pack that names itself, or a pack check that replaces a step another
pack check replaces, is a resolve error naming both.

### Failure and degraded mode

A bad preset, pack or collision stops the run before its first step with
the fix; every other gate keeps working.

### Security and tenancy

n/a: build-time configuration of the repository's own checks.

### Public interface

New: `preset: :framework`, `packs:`, `Gatehouse.Pack`, `replaces:` in
check metadata. Unchanged: `preset: :product` and keyword step lists.
Removed: `Gatehouse.Steps.defaults/1` as a writer source.

### Observability

`mix gatehouse.brief --gates` prints the preset, each pack, and each
left-out or replaced step with its reason.

### Second and third step

Products drop their hand step lists for the preset plus a pack; the
canary reports a product still on a hand list.

### Grounding

- `ops/lib/gates.ex:87-93` (`@preset_skips`), `:155-240` (`list/1`),
  `:241-402` (the hand OpenSpec list), `:435-464` (`prompt_names`),
  `:536-552` and `:641-656` (redefined steps).
- `packages/gatehouse/lib/gatehouse/preset.ex:5-34`.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec.ex:161`.
- `packages/gatehouse/lib/mix/tasks/gatehouse.install.ex:82-85`.
- `packages/lagrange_gen/priv/base/.gatehouse.exs:2-20` and
  `lib/mix/tasks/lagrange_gen.install.ex:31-46`.
- `packages/gatehouse/lib/gatehouse/gates.ex:816-837`.
- `ops/lib/canary.ex:110-122`.
