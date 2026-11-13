## Why

When an action is refused, the person should see what to fix and where: "Not enough stock: 3 left" beside the quantity field. Today a refusal is whatever the action's author passed to `add_error` or to an Ash `InvalidAttribute`: sometimes a field and a sentence, sometimes a raw text with a technical word, sometimes a bare tuple the web layer cannot place. Two things follow:

- the same cause reads differently on two screens, and a support person cannot search for "the refusal" because it has no name;
- a test, a notification and a log all have to match on text to know which refusal happened, and a rewording breaks them.

The first consumer, RESHER, counted on 2026-11-14: 21 files in `lib` build a refusal by hand, 32 reach for `InvalidArgument`, and the plans for accounting, documents and stock each define their own refusals. The platform's own web layer has no single shape to display.

## What Changes

- A refusal **catalogue**: a module that `use`s `Lagrange.ActionRefusal` and declares each refusal once with a `code` (an atom), an optional `field` (an attribute or argument), and `text` (an English message id, translated at display).
- `Lagrange.ActionRefusal.error(catalogue, code, vars)` returns an Ash invalid-class error carrying the code, the field, the message id and the values for its placeholders. A code the catalogue does not declare fails to compile when written as a literal, and raises when computed.
- The text is a gettext message id in the catalogue's domain, translated in the viewer's locale when displayed; a message with no translation shows its English id, never a blank.
- `Lagrange.ActionRefusal.codes/1` lists a catalogue's codes for tests, docs and the support person.

## Non-Goals

- Displaying the refusal. The web kit and the product's forms show an error at its field already; this change fixes what the error carries and leaves the rendering to them.
- Replacing Ash's own errors (a failed constraint, a missing required attribute). Those keep their messages; a catalogue is for the product's own business refusals.
- Translations. Russian and other locales ship as locale packages (`ship-russian-translations-as-a-locale-package`).
- A global code registry across catalogues. A code is qualified by its catalogue module.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-261` (a refusal is declared once with a code, field and text), `platform/FR-262` (a code outside the catalogue is refused at build) and `platform/FR-263` (the text is shown in the person's locale and never blank).

## Impact

- `packages/lagrange_resource`: `Lagrange.ActionRefusal` and its error struct.
- Products: nothing changes until a product declares a catalogue.

## Consumers

- RESHER: `lib/resher/tenancy/settings/validations/known_value.ex` builds its refusal by hand with `add_error`; it becomes a code in the tenancy catalogue.
- Axonn: `apps/axonn/lib/axonn/design/capture/changes/retry_fix.ex` builds a refusal by hand with `add_error`.

Cost: one macro module, one error struct, one compile check.
Escape hatch: an action still returns any Ash error; the catalogue is opt-in per refusal.
