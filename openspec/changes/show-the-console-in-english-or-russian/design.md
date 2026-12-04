## Context

The owner ordered on 2026-11-24 an English and a Russian version of the
console, with a switch between them, the Russian in general literary
Russian for a reader who is not technical, and leave to extend the texts.
The orchestrator ruled the same day, from that order, that Russian text may
live only in `apps/lagrange_console/priv/gettext/ru/LC_MESSAGES/*.po`.

The decisions below that were made before this draft (best practice, not
reopened here): Phoenix Gettext with a `LagrangeConsoleWeb.Gettext`
backend; English is the default and the msgid; a visible EN | RU switch in
the header of every page; the choice kept in a cookie and the session and
settable by `?locale=ru|en`; an unknown locale falls back to English;
`<html lang>` follows the locale; dates, times, numbers, durations and
plurals follow the locale; every visible string goes through gettext.

The sign-in, sign-out and operator enrollment pages are left out: the
sibling draft `drop-the-console-accounts-behind-the-host-basic-auth`
removes them, and `/enroll` sets an operator's password and TOTP secret
(`lagrange@aacd5e92a:apps/lagrange_console/lib/lagrange_console_web/live/enroll_live.ex:3`),
so it is operator enrollment, not machine enrollment.

## Decisions

### D1. One backend, one domain, English msgids

`LagrangeConsoleWeb.Gettext` is `use Gettext.Backend, otp_app:
:lagrange_console`. `{:gettext, "~> 1.0"}` joins the console's deps; the
umbrella `mix.lock` already holds gettext 1.0.2 and expo 1.1.1 for the web
kit, so no lock entry is added. `use Gettext, backend:
LagrangeConsoleWeb.Gettext` goes into `html_helpers/0` of
`lib/lagrange_console_web.ex`, so every template and component has
`gettext/1`, `ngettext/3` and `pgettext/2`. The catalogue is one domain,
`default`: `priv/gettext/default.pot` and
`priv/gettext/ru/LC_MESSAGES/default.po`, whose header carries the Russian
`Plural-Forms` the web kit's catalogue already uses
(`nplurals=3; plural=(n%10==1 && n%100 != 11 ? 0 : n%10>=2 && n%10<=4 && (n%100<10||n%100>=20) ? 1 : 2);`).
The catalogue areas of the Metrics page use `msgctxt "area"`, because
"landing" is both an area and a word of the land queue. Alternative
rejected: depending on `lagrange_web_kit` for its backend and plug; the
kit pulls in accounts, auth and the shell, and its plug ranks a signed-in
person's stored language, which the console has none of.

### D2. Choosing the language

A plug, `LagrangeConsoleWeb.Locale`, sits in the `:browser` pipeline right
after `:fetch_session`. It reads, in order: a valid `?locale=` value, the
session's `"locale"`, the cookie `console_locale`, else `en`. The set is
closed, `en` and `ru`, matched as strings and never turned into atoms; an
unknown or malformed value in any of the three counts as no choice. A
valid `?locale=` is written to the session and to the cookie (one year,
`http_only`, `secure`, `same_site: "Lax"`); the cookie keeps the choice when
the session cookie goes, the session carries it into a LiveView's
connected mount, which has no request cookies. The plug calls
`Gettext.put_locale(LagrangeConsoleWeb.Gettext, locale)` and assigns
`:locale`.

The same module is an `on_mount` hook, added to every `live_session`
of the router. It reads the session's `"locale"` with the same closed
match, puts the Gettext locale into the LiveView process (Gettext's locale
is per process, as the web kit's hook notes at
`packages/lagrange_web_kit/lib/lagrange_web/live/locale_hook.ex:38`),
assigns `:locale`, and attaches a `handle_params` hook that keeps the
current path and query as `:locale_address`.

### D3. The switch is two plain links

`Layouts.app` draws, after the live mark, a group labelled "Language" with
two links, `EN` and `RU` (`aria-label` "English" and "Russian",
`aria-current` on the chosen one), each to `:locale_address` with its
`locale` query value set and every other query value kept (`range`,
`page`, `who`, `kind`). A click is a full page load, so the plug stores the
choice and the page renders fresh in the new language. No LiveView event
is used: `gettext/1` reads no assign, so a re-assign would not re-render
the text (the web kit re-mounts for the same reason,
`packages/lagrange_web_kit/lib/lagrange_web/live/locale_hook.ex:28`), and
a link works with scripts off. The labels `EN` and `RU` are the same in
both languages and are not catalogue entries.

`Layouts.root` writes `<html lang={@locale}>` and the translated title.
`ErrorHTML` reads the locale from the cookie itself, since a 404 raised by
the router renders before the `:browser` pipeline runs, and renders the
status text and its one-sentence help through gettext.

### D4. Dates, times, numbers, durations and counts

A module `LagrangeConsoleWeb.Format` takes over every formatting helper
that prints words or numbers: `Waits.age/1`, `Figures.gb/1`,
`Figures.percent/1`, `Parts.until/2`, `Parts.ago/2`, `Parts.day/1`,
`Parts.tokens/1`, the `secs`, `minutes`, `usd` and `ratio` helpers of the
pages and every `Calendar.strftime` in a template. The domain modules keep
their numbers and stop formatting them.

- Day and time: English stays `Nov 19 14:05`; Russian is `19 noâbrâ, 14:05`
  (ISO 9; the month in the genitive, from twelve catalogue entries
  `Jan` to `Dec`). The order comes from the msgids `%{month} %{day} %{time}`
  and `%{month} %{day}`. Times stay 24-hour and UTC, as today.
- Numbers: Russian uses a decimal comma (`1,5`) and groups thousands
  with a no-break space; English keeps today's output (`1.5`, `60 000`),
  so no English test changes.
- Durations and counts use `ngettext` with the Russian three forms, and
  units are spelled out in Russian (`12 minut`, `3 časa`, `5 dnej`; ISO 9).
  A fractional count (`1,5`) takes the genitive singular in Russian
  (`1,5 dnâ`), which is the plural form chosen by `n = 2`; the formatter
  passes 2 for a fraction, and English then reads the plural (`1.5 d`).
  Money is `%{amount} dollara` in Russian (two decimals, so always a
  fraction) and `$%{amount}` in English.
- Short units stay short where Russian readers know them: `%`, `GB`
  (`GB` and `MB` become their Russian abbreviations).

### D5. The charts take their words and language from the page

`console.js` holds no English word after this change. `Chart.plot/1`'s
`data-plot` and the `chart-load` event both carry `words`, a map of the
chart's labels already translated on the server (`estimate`, `actual`,
`projected`, `critical path`, `waits on an unfinished change`, `now`, the
axis names and the status words), and the script formats numbers and
dates with `Intl.NumberFormat` and `Intl.DateTimeFormat` for
`document.documentElement.lang` instead of the browser's language
(`apps/lagrange_console/priv/static/assets/console.js:5`). ECharts' time
axis gets a label formatter built on the same `Intl.DateTimeFormat`, since
the bundled ECharts carries English and Chinese month names only.

### D6. The extended texts are English msgids with plain English too

Chosen: every lead paragraph, hint and rewritten empty state is a new
English msgid written in plain English, translated in `ru`. Rejected:
short English msgids with longer Russian msgstrs. Reasons: the msgid is
the English text, so `mix gettext.extract --check-up-to-date` sees each
text and a missing translation shows as an empty msgstr; an English
reader who is not technical gains the same explanation; and the English
version stays correct by construction, because it says what the Russian
says.

Where they appear (amended by section 7 of the tasks):

- **Labels**: the prototype's own labels, blocks and figures, as short in
  English as the prototype's; the Russian about as short, in literary
  Russian. Rejected: a lead paragraph above each page and a visible hint
  under each label. Reason: in Russian they doubled each tile's height
  and made labels overlap; the operator asked for the prototype's
  layout.
- **Tooltip**: each KPI tile, figure tile, catalogue figure and chart
  heading has a `?` mark (`Parts.tip/1`, `<span class="tip" tabindex="0"
  data-tip>`) whose bubble shows the extended text on hover and on
  keyboard focus. A focusable mark rather than a `title`, so a phone
  shows it on tap.
- **Empty state**: a few words that there is nothing, as in the
  prototype.

The existing panel subtitles (`span.sub`) stay as they are in English and
are translated plainly.

### D7. Data is not translated; known value sets are

Names that come from records stay as recorded: machines, projects,
changes, steps, branches, accounts, models and the command a waiting item
names. Values from a closed set the console knows (machine status, actor
type, run kind, change status, change level, wait kind, red cause,
catalogue area, kind and source, figure names) go through a function per
set with one literal `gettext` call per value, so extraction finds them;
a value outside the set prints as recorded.

### D8. Russian text lives only in the console's ru catalogue

`.gatehouse.exs`'s `text: [allow:]` gains one entry:

    {"apps/lagrange_console/priv/gettext/ru/LC_MESSAGES/*.po",
     "the console's Russian version, ordered by the owner on 2026-11-24 (show-the-console-in-english-or-russian)"}

It is not temporary like the packages' entries
(`./.gatehouse.exs:234`, which `ship-russian-translations-as-a-locale-package`
removes): the owner's order of 2026-11-24 asks for a Russian console, and
the console is Lagrange's own app, which by that change's SCR-001 carries
its own translations. The entry lands in the same commit as the
catalogue, because an entry that covers no file holding Cyrillic is a
finding (`packages/gatehouse/lib/gatehouse/text.ex:9`). Cyrillic anywhere
else under `apps/lagrange_console` (a template, a test, the script, the
`.pot`) still fails the `text` step.

For the same reason this draft holds no Cyrillic: the glossary below and
the catalogue in tasks.md write the Russian in ISO 9:1995
transliteration, which maps one Latin letter to one Cyrillic letter and
back (`a b v g d e ë ž z i j k l m n o p r s t u f h c č š ŝ ʺ y ʹ è û â`
for `a` to `â` of the Russian alphabet in its order; capitals likewise).
The msgstrs hold no other Latin letters, and placeholders `%{...}` stay
as they are, so the conversion back is mechanical. Task 2.1 does it with a
short script run once and not committed.

### D9. The catalogue is checked by the console's own test

The repository's `gettext` step checks `packages/*` only
(`ops/lib/gates.ex:828`). Widening it would touch `ops/` for one app; a
console test does the same work inside the console's suite: it runs
`mix gettext.extract --check-up-to-date` in `apps/lagrange_console`,
and reads `ru/LC_MESSAGES/default.po` with `Expo.PO` to fail on an empty
msgstr, a `fuzzy` flag or an obsolete entry. Skipped: adding the console
to the `gettext` gate step.

### D10. The Russian style

General literary Russian for a reader who is not technical, by the
glossary below. No loop jargon and no anglicisms: never `gejt`, `lejn`,
`slot`, `kommit`, `deploj`, `merž`, `pajplajn`, `fiča`, `ranner`,
`limit tokenov` (ISO 9) or the like; say what the thing does. Full
sentences in leads and empty states; short noun phrases in labels and
table headers. The percentile marks become words (`p50` is "usually",
`p90` "9 out of 10 no longer than"). Abbreviations a general reader knows
stay (`%`, the Russian `GB` and `MB`, `II` for "AI"). Typography: Russian
quotation marks `«»`, no em or en dash anywhere; ranges are written as
"from 1 to 6 hours".

### D11. Tests reach the pages the way the base does

Until `drop-the-console-accounts-behind-the-host-basic-auth` lands, a
page test signs in with `operator_conn/1`; after it lands, a bare conn
reaches every page. The tests here take the conn from one helper so that
change edits one line. Neither change's order depends on the other.

## Risks

- A new string added later in English only renders in English in the
  Russian version. The catalogue test (D9) and the per-page render test
  (`monitoring-console/FR-029/S2`) fail on it.
- Longer Russian labels can wrap in the header and the KPI tiles; task
  4.2 checks every page at 1280 px and 390 px wide.
- Pages that approved but unbuilt changes add (Apps, Nodes, Hot paths,
  Database, Errors, Logs, Log volume, Problems) come under
  `monitoring-console/FR-029` when built.

## Evidence

MEASURED 2026-11-24 on origin/main `526adf831` (`apps/lagrange_console`).

Counted strings per page. "In templates today" is the number of distinct
English text pieces in each file's `~H` templates (text nodes and the
`title`, `aria-label`, `label`, `sub` and `page` attributes; a piece split
by an interpolation counts once per piece), counted by a script over the
files. "Catalogue entries" are the msgids this change produces for the
page (tasks.md, Appendix A), counting a plural pair once; they also cover
the strings built in code today (the page names, ranges, statuses,
units, durations, month names, catalogue names, chart words). "New or
reworded" are entries whose English text is not in the source today: the
lead paragraphs, hints and rewritten empty states.

| Page or part | Source | In templates today | Catalogue entries | New or reworded |
|---|---|---:|---:|---:|
| Shared: header, parts, chart panel, formats | `components/layouts.ex`, `components/parts.ex`, `components/chart.ex`, `live/live_page.ex`, `lagrange_console/waits.ex`, `lagrange_console/figures.ex` | 45 | 111 | 26 |
| Overview | `live/overview_live.ex` | 26 | 29 | 7 |
| Machines | `live/machines_live.ex` | 30 | 28 | 5 |
| Waiting | `live/waiting_live.ex` | 22 | 27 | 8 |
| Changes | `live/changes_live.ex` | 34 | 45 | 6 |
| Gates | `live/gates_live.ex` | 37 | 37 | 7 |
| Spend | `live/spend_live.ex` | 15 | 16 | 6 |
| Delivery | `live/delivery_live.ex` | 40 | 48 | 8 |
| Metrics | `live/metrics_live.ex`, `lagrange_console/catalog.ex` | 9 | 66 | 22 |
| Chart script | `priv/static/assets/console.js` | 9 words | 9 | 0 |
| Error pages | `controllers/error_html.ex` | 0 | 4 | 4 |
| Total | | 258 and 9 words | 420 | 99 |

A page's own count is lower than what it shows: every page also draws the
shared header (16 entries) and the shared parts it uses. The catalogue
names 26 figures in 9 areas from 6 sources
(`apps/lagrange_console/lib/lagrange_console/catalog.ex:8`); 25 figure
names are distinct ("Gate runs" appears twice).

Other measurements:

- No Lagrange app uses Gettext; `packages/lagrange_web_kit` does
  (`packages/lagrange_web_kit/lib/lagrange_web/gettext.ex:1`, a plug, an
  `on_mount` hook and a Russian `default.po` of 98 msgids with the
  three-form Russian `Plural-Forms`).
- `mix.lock` holds gettext 1.0.2 and expo 1.1.1.
- `./.gatehouse.exs:231` to `:241` set `cyrillic: :forbid` with four allow
  entries; none covers `apps/`.
- `ops/lib/gates.ex:828` limits the `gettext` step to
  `packages/*/{lib,priv/gettext}/**`.
- At 11:20 `git ls-remote origin 'refs/ids/monitoring-console/*'` named
  no id and the highest `monitoring-console/FR-` id on any origin branch
  tip was `FR-020`; by the claim (`mix gatehouse.openspec.id_next
  monitoring-console --count 4`, 11:50) sibling drafts held `FR-021` to
  `FR-027`, and this change claimed `FR-028` to `FR-031`.
- The router mounts every page in one `live_session :operator`
  (`lagrange@aacd5e92a:apps/lagrange_console/lib/lagrange_console_web/router.ex:40`).

## Glossary

Every term the console shows, with its Russian wording in ISO 9 (D8).
The full catalogue, string by string, is tasks.md Appendix A.

| The console shows | Russian wording (ISO 9) |
|---|---|
| agent, AI agent | II-pomoŝnik |
| subagent | vspomogatelʹnyj II-pomoŝnik |
| orchestrator | II-koordinator |
| person | čelovek |
| loop (actor) | avtomatičeskaâ rabota |
| lane, loop run, task run | rabota nad zadačej |
| gate, gate run | proverka kačestva |
| gate step | ètap proverki |
| slot | rabočee mesto |
| warm-slot pool | zapas gotovyh rabočih mest |
| seat, heavy-run seat | mesto dlâ bolʹših proverok |
| deploy | vypusk novoj versii |
| deployer | vypusk versij |
| land, landing, merge | prinâtie izmenenij v osnovnuû versiû |
| main | osnovnaâ versiâ |
| land queue | očeredʹ na prinâtie |
| batch, train | partiâ |
| hold | pauza |
| ask | vopros, kotoryj ždët otveta |
| item | punkt na rassmotrenii |
| change (OpenSpec) | dorabotka |
| OpenSpec | plany dorabotok |
| repo, repository, project | proekt |
| token, tokens | edinica raboty II, obʺëm raboty II-pomoŝnikov |
| token budget, account limit | predel podpiski, obʺëm raboty II-pomoŝnikov |
| account (agent account) | podpiska |
| turn | šag II-pomoŝnika |
| red, failed run | neprojdennaâ proverka |
| false red | ložnaâ trevoga |
| flaky | slučajnyj sboj |
| defect | ošibka v rabote |
| overload | peregruzka servera |
| environment | nepoladka na servere |
| drift | smena instrumentov |
| first pass | s pervogo raza |
| lead time | srok ot odobreniâ do prinâtiâ |
| return (train return) | vozvrat na ispravlenie |
| SCR | izmenenie plana |
| compile | sborka programmy |
| lane setup | podgotovka rabočego mesta |
| cache, cached | prošlye rezulʹtaty |
| unaffected, skip | ne zatronuto |
| wall time | obŝee vremâ |
| median, p50 | obyčno |
| p90 | 9 iz 10 ne dolʹše |
| p95 | 19 iz 20 ne dolʹše |
| estimate | ocenka |
| actual | fakt |
| forecast, projected | prognoz |
| critical path | cepočka, ot kotoroj zavisit srok |
| draft | černovik |
| approved | odobrena |
| in progress | v rabote |
| verified | proverena |
| archived, done | zaveršena, gotova |
| stale | davno bez dviženiâ |
| machine, host | server |
| CPU | processor |
| cores | âdra processora |
| load | nagruzka |
| memory, RAM | pamâtʹ, operativnaâ pamâtʹ |
| disk | disk |
| BEAM run queue | očeredʹ zadač platformy |
| BEAM processes | vnutrennie processy platformy |
| host agent | programma sbora dannyh na servere |
| enrolled | podklûčën |
| never reported | ni razu ne vyhodil na svâzʹ |
| online, late, offline | na svâzi, dannye zapazdyvaût, ne na svâzi |
| not collected | poka ne sobiraetsâ |
| live | v realʹnom vremeni |
| range, window | period |
| metric, event, state | izmerenie, sobytie, sostoânie |
| min, h, d, s | minuta, čas, denʹ, sekunda (s čislom, po pravilam čisla) |
| GB, MB | GB, MB |
| $ | dollara (posle summy) |
