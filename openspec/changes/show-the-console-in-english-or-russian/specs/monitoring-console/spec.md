## ADDED Requirements

### Requirement: `monitoring-console/FR-028` - every page reads in English or Russian, chosen by a switch in the header

Every console page SHALL draw, in its header, a language switch of two
links, `EN` and `RU`, each to the current page with its other query
values kept, the chosen one marked `aria-current`. A request with
`?locale=en` or `?locale=ru` SHALL render in that language and SHALL keep
the choice in the session and in a cookie, so later pages and later visits
render in it. A request with no valid choice in its query, session or
cookie SHALL render in English; an unknown or malformed value SHALL count
as no choice and SHALL NOT raise. A LiveView's connected render SHALL use
the same language as its first render. `<html lang>` SHALL name the
language the page renders in.

#### Scenario: the switch keeps the choice across pages {#monitoring-console/FR-028/S1}
- **GIVEN** a conn that reaches the console's pages, with no language chosen
- **WHEN** it opens `/gates?range=7d`, follows the header's `RU` link, then opens `/waiting` and `/machines` with the cookies of that response, and connects a LiveView on `/waiting`
- **THEN** the `RU` link is `/gates?locale=ru&range=7d` (query values in any order), each later page has `<html lang="ru">`, holds the Russian page name of the Waiting page in its header and marks `RU` with `aria-current`, and the connected render holds the same Russian heading as the first render

#### Scenario: the cookie outlives the session {#monitoring-console/FR-028/S2}
- **GIVEN** a response to `/?locale=ru`
- **WHEN** a new conn carrying only that response's `console_locale` cookie, and no session, opens `/spend`
- **THEN** the page has `<html lang="ru">`

#### Scenario: an unknown language is English {#monitoring-console/FR-028/S3}
- **GIVEN** a conn with no language chosen
- **WHEN** it opens `/?locale=fr`, `/?locale=` and `/?locale=ru%00`, and a conn whose `console_locale` cookie is `xx` opens `/`
- **THEN** each answers 200 with `<html lang="en">` and the English page names, and no response sets a `console_locale` cookie

#### Scenario: English stays as it was {#monitoring-console/FR-028/S4}
- **GIVEN** a conn with no language chosen and the fixtures of the existing page tests
- **WHEN** the existing console page tests run
- **THEN** they pass unchanged, except for the assertions on the empty states this change rewrites

### Requirement: `monitoring-console/FR-029` - every visible string comes from the catalogue, and Russian text lives only in its Russian file

Every string the console shows SHALL come from the
`LagrangeConsoleWeb.Gettext` backend with its English text as the msgid:
page names, headings, labels, table headers, legends, hints, lead
paragraphs, empty states, flash messages, chart words, units, month names
and error pages. Names that come from records SHALL show as recorded. The
committed `default.pot` SHALL be what `mix gettext.extract` writes, and
the Russian catalogue `priv/gettext/ru/LC_MESSAGES/default.po` SHALL hold
a non-empty, non-fuzzy msgstr for every msgid and no obsolete entry. A
page rendered in Russian SHALL ask the backend for no msgid the Russian
catalogue lacks. The repository's `text` check SHALL allow Cyrillic in
`apps/lagrange_console/priv/gettext/ru/LC_MESSAGES/*.po` and SHALL still
fail Cyrillic anywhere else under `apps/lagrange_console`.

#### Scenario: the catalogue is current and complete {#monitoring-console/FR-029/S1}
- **GIVEN** the committed `apps/lagrange_console/priv/gettext`
- **WHEN** `mix gettext.extract --check-up-to-date` runs in `apps/lagrange_console` and the Russian `default.po` is read
- **THEN** the extract exits 0, and the Russian file has no msgstr that is empty, no `fuzzy` flag and no obsolete entry

#### Scenario: every page renders in Russian with nothing left untranslated {#monitoring-console/FR-029/S2}
- **GIVEN** the fixtures that fill every panel of every page (machines reporting and never reported, runs, waits, changes, gate steps, spend, delivery events) and the same pages with no records
- **WHEN** each page (`/`, `/machines`, `/machines/:name`, `/waiting`, `/changes`, `/gates`, `/spend`, `/delivery`, `/metrics`) and a missing page are rendered with `?locale=ru`, both the first and the connected render
- **THEN** the backend reports no missing Russian translation, no rendered text node equals an English msgid whose Russian msgstr differs, and every `data-plot` and `chart-load` payload carries its `words` in Russian

#### Scenario: Russian is allowed only in the Russian catalogue {#monitoring-console/FR-029/S3}
- **GIVEN** a copy of the repository's `.gatehouse.exs` in a temporary git tree holding a Cyrillic line in `apps/lagrange_console/priv/gettext/ru/LC_MESSAGES/default.po`, in `apps/lagrange_console/lib/lagrange_console_web/live/overview_live.ex`, in `apps/lagrange_console/priv/gettext/default.pot` and in `apps/lagrange_console/priv/gettext/ru/LC_MESSAGES/notes.txt`
- **WHEN** the `text` check runs over that tree
- **THEN** it names the three files outside the allowed glob and does not name the `.po` file

### Requirement: `monitoring-console/FR-030` - dates, numbers, durations and counts read in the chosen language

In Russian the console SHALL print a day with the month's name in the
genitive (`19 noâbrâ, 14:05` in ISO 9 transliteration), times in 24 hours,
decimals with a comma, thousands grouped by a no-break space, durations
and counts with the Russian plural forms and their units spelled out, a
fractional count in the genitive singular, and money as the amount
followed by the word for dollars. In English the console SHALL print what
it prints today. The charts SHALL format their numbers and dates in the
page's language, not the browser's.

#### Scenario: a duration and a count in both languages {#monitoring-console/FR-030/S1}
- **GIVEN** the durations 60, 120, 300, 3600, 7200, 18000 and 129600 seconds, the counts 1, 2, 5, 11, 21 and 22, the amount 1234.5 dollars and the token count 60000
- **WHEN** `LagrangeConsoleWeb.Format` prints each with the locale `en`, then `ru`
- **THEN** English reads `1 min`, `2 min`, `5 min`, `1 h`, `2 h`, `5 h`, `1.5 d`, `$1234.50` and `60 000` as today, and Russian uses the forms of the catalogue for one, few and many (1 and 21 the first, 2 and 22 the second, 5 and 11 the third), `1,5` with the genitive singular of "day", `1234,50` with the word for dollars, and `60` and `000` joined by a no-break space

#### Scenario: a day and time in both languages {#monitoring-console/FR-030/S2}
- **GIVEN** the moment 2026-11-19 14:05 UTC
- **WHEN** it is printed as a day and time, and as a day, in `en` and in `ru`
- **THEN** English reads `Nov 19 14:05` and `Nov 19`, and Russian reads the day, the genitive month name from the catalogue and `14:05`, with no English month name

#### Scenario: the chart script holds no English word and no browser locale {#monitoring-console/FR-030/S3}
- **GIVEN** `apps/lagrange_console/priv/static/assets/console.js`
- **WHEN** it is read
- **THEN** it holds none of the chart words of the catalogue as a literal, no `toLocaleString(undefined` call, and it reads the language from `document.documentElement.lang`

### Requirement: `monitoring-console/FR-031` - each figure explains itself on hover, and the labels stay short

Each page SHALL show the blocks, figures and labels of the console
prototype, as short in English as the prototype's and in Russian about
as short, in literary Russian. Each KPI, figure tile, catalogue figure
and chart SHALL carry a tooltip, shown on hover and on keyboard focus,
that says in plain words for a reader who is not technical what the
figure means and when it is worth a look. No page SHALL hold a lead
paragraph or a hint under a label. Each empty state SHALL say in a few
words that there is nothing. Each text SHALL exist in English and in
Russian, the Russian worded by the glossary of this change, with none of
the loop's jargon.

#### Scenario: every figure explains itself on hover {#monitoring-console/FR-031/S1}
- **GIVEN** the fixtures of `monitoring-console/FR-029/S2`
- **WHEN** each of the eight pages renders in `en` and in `ru`
- **THEN** each `.kpi`, `.rm` tile, catalogue figure and chart heading holds one `.tip` with a non-empty `data-tip` and a focusable `tabindex`, no page holds a `p.lead` or a `.hint`, and the tooltips differ between the two languages

#### Scenario: an empty page says so in a few words {#monitoring-console/FR-031/S2}
- **GIVEN** no records at all
- **WHEN** each page renders in `en` and in `ru`
- **THEN** each empty panel holds its empty text from the catalogue in that language, and no empty text is longer than eight words

#### Scenario: the Russian avoids the loop's jargon {#monitoring-console/FR-031/S3}
- **GIVEN** the Russian `default.po`
- **WHEN** its msgstrs are read
- **THEN** none holds a word of the jargon list of design D10 (the Cyrillic forms of `gejt`, `lejn`, `slot`, `kommit`, `deploj`, `merž`, `pajplajn`, `fiča`, `ranner`, `token`), none holds an em or en dash, and every placeholder of a msgid appears in its msgstr
