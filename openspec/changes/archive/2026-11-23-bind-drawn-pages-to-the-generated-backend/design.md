## Context

The evidence comes from the coder's tool calls in Axonn run `01a1eeea` (proposal). The rule of `platform/FR-232` stands: the generator edits a drawn template only when asked, and only where it is asked.

## Decisions

- **D1. A form is addressed by template and index.** `--form N` counts `<form` and `<.form` openings in the template, starting at 1. With one form, it can be left out. With several, a missing `--form` lists them with their lines and binds none. The edit is the form's opening tag, its inputs' `name` attributes, and one hidden input when an update or delete needs the row id. Enforcement: the bytes outside those spans are equal before and after, which S2 asserts.
- **D2. Matching.** By `name`, then by label text against `LagrangeGen.humanize(field)`, then by type when there is one candidate. Unmatched inputs and fields are returned as Igniter notices with their lines. The operation's form module (`LagrangeGen.Forms`) is the target's source of truth.
- **D3. Accounts.** A form is a sign-in form when it has an email input, a password input and nothing else required. It is a sign-up form when it has more fields or a password confirmation. Extra fields go through the register action's `accept`. A field the user resource lacks is added to it by composing `lagrange_gen.gen.field`, which brings its migration.
- **D4. Probe findings.** Each finding keeps its text and gains `rule` (a stable atom) and `fix` (one line). The usage rules carry the table of rules, generated from the same list, so that a test fails when a rule has no row.

## Reuse record (Principle XI)

| Need | Candidates looked at | Taken |
|---|---|---|
| operation's fields and target | `LagrangeGen.Forms`, `LagrangeGen.Operations`, `LagrangeGen.Mounts` | `Forms` and `Operations`; `Mounts` stays the uninvited placer |
| test for a bound form | `LagrangeGen.OperationTest` | as is, pointed at the drawn page |
| accounts routes and register action | `LagrangeGen.Accounts`, `lagrange_gen.gen.field` | both |
| rule table | `LagrangeApp.Probe` findings, `usage-rules.md` | both, with the table generated |
