## Why

The owner ordered on 2026-11-24: "Add a switch from the English to the
Russian version of the Lagrange console. The Russian version must be in
general, literary Russian without hard technical terms, so it carries the
idea to a customer who is not technical; you may extend the texts and
descriptions for that."

The console speaks English only, and in the loop's own words. Every page
writes its text into the template: the header's page names are a literal
list (`apps/lagrange_console/lib/lagrange_console_web/components/layouts.ex:5`),
the project switch says "all projects"
(`apps/lagrange_console/lib/lagrange_console_web/components/layouts.ex:50`)
and the root layout fixes `<html lang="en">`
(`apps/lagrange_console/lib/lagrange_console_web/components/layouts.ex:67`).
The figure names come from a literal table
(`apps/lagrange_console/lib/lagrange_console/catalog.ex:8`), durations are
built as `"N min"`, `"N h"` and `"N d"`
(`apps/lagrange_console/lib/lagrange_console/waits.ex:175`), and a day and
time prints English month abbreviations
(`apps/lagrange_console/lib/lagrange_console_web/components/parts.ex:376`).
The charts carry their own English words and format numbers and dates in
the browser's language, not the page's
(`apps/lagrange_console/priv/static/assets/console.js:5`,
`apps/lagrange_console/priv/static/assets/console.js:63`). The console
does not depend on `gettext` at all
(`apps/lagrange_console/mix.exs:32`).

The words themselves are the loop's: gate, lane, slot, seat, land, train,
red, turn, token. A customer who is not technical cannot read "Failures
caught alone" or "Train returns per change", in either language. No page
says what it is for, and an empty panel says "Nothing queued." without
saying whether that is good.

Russian text is forbidden in the repository outside an allowlist
(`./.gatehouse.exs:231`), and the allowlist covers only the packages'
catalogues (`./.gatehouse.exs:234`). An allowlist entry that covers no file
holding Cyrillic is itself a finding
(`packages/gatehouse/lib/gatehouse/text.ex:9`), so the entry must arrive
with the catalogue. The repository's `gettext` gate step checks only
`packages/*` (`ops/lib/gates.ex:827`), so the console's catalogue needs
its own check.

The web kit already solves the same problem for products: one Gettext
backend, a plug that decides the language, a session key that carries it
into a LiveView (`packages/lagrange_web_kit/lib/lagrange_web/plugs/locale.ex:105`)
and an `on_mount` hook that puts it into the LiveView process
(`packages/lagrange_web_kit/lib/lagrange_web/live/locale_hook.ex:59`).
The console reuses that pattern, not the module: the kit's plug reads a
signed-in person's stored language from the accounts, which the console
does not have.

## What Changes

- **An EN | RU switch on every page.** The header holds two links, `EN`
  and `RU`, that reload the current page in the other language. The
  choice is kept in a cookie and the session, can be set by
  `?locale=ru` or `?locale=en`, and an unknown value counts as no choice,
  so the page is English. `<html lang>` follows the choice.
- **Every visible string goes through the console's Gettext backend.**
  `LagrangeConsoleWeb.Gettext`, English msgids, one Russian catalogue at
  `apps/lagrange_console/priv/gettext/ru/LC_MESSAGES/default.po`. That
  covers page names, headings, table headers, figure names, legends,
  hints, empty states, flash messages, chart words and error pages.
- **Dates, times, numbers, durations and counts follow the language.**
  Russian month names, 24-hour time, a decimal comma, units spelled out
  ("12 minut" in ISO 9, not "12 min") and Russian plural forms through `ngettext`.
  The charts take their words and their language from the page.
- **The console explains itself, in both languages.** Each page opens
  with a short paragraph on what it shows and why it matters to the
  business; each figure and chart has a one-sentence hint; each empty
  state says in plain words why there is nothing and whether that is good.
  The Russian is general literary Russian without loop jargon, by the
  glossary in design.md.
- **The Russian catalogue is the one Russian file in the console.** The
  `text: [allow:]` list in `.gatehouse.exs` gains exactly
  `apps/lagrange_console/priv/gettext/ru/LC_MESSAGES/*.po`; Cyrillic
  anywhere else in the console still fails the `text` step.

## Non-Goals

- The sign-in, sign-out and operator enrollment pages and their flashes.
  They go by `drop-the-console-accounts-behind-the-host-basic-auth`
  (draft on `draft/consauth-1124`); `/enroll` is operator enrollment
  (`apps/lagrange_console/lib/lagrange_console_web/live/enroll_live.ex:3`
  sets an operator's password and TOTP), so it is not translated.
- Other languages. The switch takes a closed set of two.
- Translating data: machine, project, change, step, branch, account and
  model names and the commands a waiting item names stay as recorded.
- Pages that approved changes add later (`watch-the-products-running-on-the-platform`):
  they come under the same requirement when they are built.
- Moving the console's Russian into a product. The console is Lagrange's
  own app and carries its own translations, as SCR-001 of
  `ship-russian-translations-as-a-locale-package` has each product do.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `monitoring-console`: adds `monitoring-console/FR-028` (the language
  switch), `monitoring-console/FR-029` (every string translated, the
  Russian text in the catalogue only), `monitoring-console/FR-030`
  (dates, numbers and counts in the chosen language) and
  `monitoring-console/FR-031` (each page, figure and empty state explains
  itself).

## Impact

- `apps/lagrange_console`: a Gettext backend and catalogue, a locale plug
  and `on_mount` hook, a format module, every template and the chart
  script; `gettext` joins its deps (already in `mix.lock` at 1.0.2).
- `.gatehouse.exs`: one `text: [allow:]` entry.
- Every existing console test that matches English text keeps passing in
  English; the ones that match a rewritten empty state are updated.
