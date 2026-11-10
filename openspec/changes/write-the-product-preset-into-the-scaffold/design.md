## Context

`Gatehouse.Gates` already expands `gates: [preset: :product]` into the
preset's steps followed by the steps the project lists, minus `skip:`
entries, and picks the diff planner (`Gatehouse.Planner.diff/1`) under a
preset. Three writers predate that reader and list steps by hand (see
proposal.md, Why).

## Goals / Non-Goals

**Goals:** a product written today starts on the preset and passes its
first `mix precommit`.

**Non-Goals:** a lag check for hand-written ladders, and steps outside
the preset (`complexity`, `boundary`, `ash_codegen`, `migrations.check`).
Those belong to the preset's own change.

## Decisions

### D1. Name the preset and keep only the generator's own steps

The base template becomes:

```elixir
[
  gates: [
    preset: :product,
    precommit: [
      {:test_hygiene, LagrangeGen.TestHygiene.Check},
      {:"restated deps", LagrangeGen.RestatedDeps.Check},
      {:"encapsulated libraries", LagrangeGen.Encapsulated.Check}
    ],
    prepush: [same three]
  ],
  tests: [...unchanged]
]
```

`lagrange_gen.install`'s `@gatehouse_exs` does the same and adds
`:usage_rules` (`verification/FR-990`). `lagrange_kernel.install` writes
`[gates: [preset: :product]]` when `.gatehouse.exs` is absent, through
the same `Igniter.exists?/2` guard `lagrange_gen.install` uses.

Alternative rejected: have `lagrange_kernel.install` compose
`lagrange_gen.install`. That makes kernel install pull in usage_rules
and skills, which belongs to a separate request.

### D2. Skips are decided by running the starter, not in advance

Task 2 runs `mix precommit` in the starter product of `Ops.Starter`. Each
preset step that is red on a fresh product either gets fixed in the
template, when the fault is in what the template writes, or gets a
`skip:` entry with a reason that names the change it waits for. The
expected candidate is `connection`, which waits for
`port-the-products-to-the-standard-connection`. Every skip is printed by
`mix gatehouse.brief --gates` (`testing/FR-1132`).

### D3. Enforcement

- `verification/FR-066/S2`, `S4` and `S5` fail when a writer lists steps
  by hand instead of naming the preset.
- `testing/FR-1185/S1` runs in `Ops.Starter.check/1`, which the
  `packages compile alone` step runs. A preset step that turns red on a
  fresh product fails Lagrange's own precommit, not a product's first day.

### Reuse record

| Candidate | Use |
|---|---|
| `Gatehouse.Preset.steps/2`, `Gatehouse.Gates` preset reader | Adopted unchanged. |
| `Gatehouse.Planner.diff/1` | Adopted: a preset selects it with no setting. |
| `Igniter.exists?/2` guard in `lagrange_gen.install` | Reused in `lagrange_kernel.install`. |
| `Ops.Starter.check/1` | Extended with one `mix precommit` run in the generated product. |
| `generate-a-product-that-boots-from-its-declaration` | Not reused: approved, unbuilt, and lands after four other changes. This change is its first step and does not conflict with it. |

## Risks / Trade-offs

- [The starter's precommit adds time to `packages compile alone`] → the
  starter is already compiled at that point, and the preset's diff
  planner runs only unaffected-free steps on a fresh tree. The added
  seconds are recorded in the task's evidence.
- [A preset step added later turns the starter red] → that is the
  intended signal: the preset change that adds the step must fix the
  template or add a skip with a reason.

## Migration Plan

Template and installer edits only. Existing products keep their
`.gatehouse.exs`. Rollback is a revert.
