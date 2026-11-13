## Context

Ash actions return errors through `Ash.Changeset.add_error/2` and the error classes in `Ash.Error`. `InvalidAttribute` carries a field, a message and variables, but no stable code. The platform already ships a gettext backend per package, and English is the only language in the repository text; locales are packages.

## Decisions

- **A catalogue is a module with a macro.** `refusal :stock_insufficient, field: :quantity, text: "Not enough stock: %{left} left"` stores the code, the field and the English message id in module attributes and defines `codes/0` and a function per code. Alternative: one global table in the platform. A global table couples every product to one list; a module per area keeps the owner next to the logic.
- **The text is a message id, translated at display.** The error stores the id and the values; the web edge translates it with the viewer's locale through the product's gettext backend. Alternative: translate when the error is built. That fixes the locale of the server process, not the viewer's, and a job that refuses has no viewer.
- **A literal code is checked at build.** `error(Catalogue, :code, vars)` is a macro: a literal code not in the catalogue is a compile error naming the catalogue and its codes. A code held in a variable is checked when called and raises `ArgumentError`. This is the same split `Ecto` uses for field names.
- **The error is Ash invalid-class with extra fields.** `Lagrange.ActionRefusal.Error` uses `Ash.Error.Exception` with class `:invalid` and fields `code`, `catalogue`, `field`, `message_id`, `vars`. Ash code that handles invalid errors keeps working, and a form that reads `field` places it. Alternative: wrapping `InvalidAttribute`. It has no code, and a code in `vars` is invisible to a pattern match.
- **Never blank.** When the gettext backend has no translation for the id in the locale, it returns the id with its variables filled in, which is what gettext does for a missing message; the test pins it so a change in gettext cannot hide a refusal.
- **A code is a plain atom.** The product's naming grammar for codes is its own standard; the platform checks only that a code is an atom unique in its catalogue.

## Reuse record

- `Ash.Error.Exception` and `Ash.Error.Changes.InvalidAttribute`: the error class and the field convention.
- Per-package gettext backends (`Lagrange.Accounts.Gettext`, `Lagrange.Billing.Gettext`, `LagrangeWeb.Gettext`): the message-id and variable convention. A catalogue names its backend and domain (`use Lagrange.ActionRefusal, gettext: MyApp.Gettext, domain: "stock"`); this change adds no backend, only the `gettext` dependency to `lagrange_resource`.
- `Gatehouse.Refusal` (`priv/refusal_fixes.tsv`): a different "refusal", a gate's fix line; the name `ActionRefusal` keeps the two apart. `Lagrange.Engine.Port.AgentRuns.Refused` is an agent-run outcome and shares nothing.
- `ship-russian-translations-as-a-locale-package`: where translations of a catalogue's ids ship.
- Considered and rejected: a bare tuple convention `{:error, {code, field}}` (loses Ash's error plumbing), extending `InvalidAttribute` (not ours to extend).

## Enforcement

The macro refuses an unknown literal code at compile. A source rule in a product's catalogue can forbid `add_error` with a text outside the catalogue (`ship-more-ash-way-source-rules` gives the shape).

## Risks / Trade-offs

- **A message id edited for wording breaks the translation key.** The id is the English text, as gettext has it; an edit is a retranslation. The code is the stable name.
- **A job refusing without a viewer.** It stores the id and values; whoever shows it translates.

## Open Questions

- Should the web kit's form error rendering read `code` to pick an icon or help link? Not here; it is the web kit's change once the error exists.
