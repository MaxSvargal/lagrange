## Context

- `LagrangeGen.Forms` builds each operation's form from the operation's
  inputs and fields: text, number, date, select, textarea, checkbox,
  toggle, and record forms with a hidden `id`.
- `LagrangeGen.Operations.entry/1` writes `%{slug:, entity:, kind:,
  inputs:}`; `operation/1` in the generated dispatcher finds an entry by
  name (the plain controller's `refill/1` uses it).
- `sent/1` inlines `inputs ++ files` into each clause; `OperationTest`
  inlines `operation.inputs` as `@inputs`.

## Decisions

### D1. One style module, written once

`priv/templates/form_style.ex` is `MyAppWeb.FormStyle` with `def
class(part)` returning `""` for each of `:form`, `:label`, `:input`,
`:select`, `:textarea`, `:checkbox`, `:button`, `:errors`. Forms write
`class={MyAppWeb.FormStyle.class(:input)}` on each visible part. The
file goes through `LagrangeGen.create_once/3`, so a changed module is
never overwritten.

### D2. The list carries files, clauses read it

`entry/1` adds `files:` to each entry. The generated dispatcher gains
`defp inputs(slug)`, returning `entry.inputs ++ entry.files` for the
slug, and each clause calls `input(params, resource, inputs(:slug),
...)`. `OperationTest` sets `@inputs Operations.operation(:slug).inputs`
instead of a literal.

## Reuse record

- `LagrangeGen.create_once/3`: written-once files, as
  `config/runtime.exs` in `gen.owner_area`.
- The generated dispatcher's `operation/1` lookup, used by the
  controller already.
- `LagrangeGen.Template` for the new template, checked as
  `platform/FR-098` requires.
- Considered and not used: `LagrangeWeb.Shell.CoreComponents` for the
  form parts. Those carry the shell's look; a product's forms carry the
  product's.

## Enforcement

- `platform/FR-230`:
  `packages/lagrange_gen/test/lagrange_gen/forms_test.exs`, rendering
  generated forms in both renders with a style module that sets every
  class.
- `platform/FR-231`:
  `packages/lagrange_gen/test/lagrange_gen/operations_test.exs`, over
  the generated dispatcher and test sources and a compiled fixture.

## Risks / Trade-offs

- [Golden churn] every form golden changes once.

## Migration Plan

D1, then D2. Neither changes behaviour of an existing application.

## Open Questions

None.
