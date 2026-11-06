## Why

A generated application is a starting point that a person or a coding
agent then changes. Two facts of every generated operation form are
written in several places, so the first change to either touches many
files and misses one.

- **The look of a form.** `LagrangeGen.Forms` writes each form's
  `<form>`, `<label>`, `<input>`, `<select>`, `<textarea>`, checkbox and
  `<button>` with no class at all. Styling the generated forms means
  editing every form module, and the next generated operation arrives
  unstyled.
- **An operation's inputs.** `LagrangeGen.Operations.entry/1` writes
  the inputs into the dispatcher's operations list, every `run/3` clause
  inlines them again through `sent/1` (`Operations` and
  `Operations.Scoped`), and `LagrangeGen.OperationTest` writes them a
  third time as `@inputs`. Adding a field to an operation by hand means
  three edits that must agree; missing the clause makes the field
  silently ignored (`ignored/2` drops it), which a person sees as a
  value that never saves.

## What Changes

- **Every generated form takes its classes from one module
  (`platform/FR-230`).** The generator writes
  `lib/<app>_web/form_style.ex` once, with an empty class for each part
  (form, label, input, select, textarea, checkbox, button, errors), and
  every generated form reads its classes from it. A hidden input
  carries none. A module a person changed is kept.
- **An operation's inputs are written once (`platform/FR-231`).** The
  dispatcher's operations list is the one place; each `run/3` clause
  and the generated operation test read the inputs from it.

## Non-Goals

- A component library. Generated forms stay plain HTML in the
  product's own modules; the shell's components keep their own look.
- Styling the forms. The module ships empty; the look is the
  product's.
- Changing which inputs an operation has. The plan decides, as today.

## Metric

- Files to edit to give every generated form a class: one per form
  today; target 1.
- Places in the dispatcher and its test that name an operation's inputs:
  3 today; target 1.

## Risks and decided questions

- **Q1. A module of functions or a map?** Decided: a module with one
  `class/1` function over part atoms, so a person can compute a class
  (by part and state) without a format change.
- **Q2. Existing applications?** Decided: `mix lagrange.upgrade` does
  not rewrite existing forms. New forms written into an application with
  no `form_style.ex` create it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-230` and `platform/FR-231`.

## Impact

- `packages/lagrange_gen/lib/lagrange_gen/forms.ex`: class attributes
  read from the style module.
- A new template `priv/templates/form_style.ex`, written once by the
  build and by `gen.operation`.
- `packages/lagrange_gen/lib/lagrange_gen/operations.ex`,
  `operations/scoped.ex`: clauses read `inputs/1` of the list.
- `packages/lagrange_gen/lib/lagrange_gen/operation_test.ex`: reads the
  dispatcher.
- The generator goldens.

## Consumers

- Axonn: its coding agent styles generated forms in one file. No call
  changes.
- Reelsberry, RESHER: none.
