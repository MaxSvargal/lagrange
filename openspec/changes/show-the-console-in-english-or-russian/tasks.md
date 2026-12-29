## 1. The language and the switch (`monitoring-console/FR-028`)

- [x] 1.1 Write `monitoring-console/FR-028/S1` to `S3` first in `apps/lagrange_console/test/lagrange_console_web/locale_test.exs`, reaching the pages through the one conn helper of design D11; red on the base, which has no switch and fixes `lang="en"`. Then add `{:gettext, "~> 1.0"}` to `apps/lagrange_console/mix.exs`, `LagrangeConsoleWeb.Gettext` (design D1) with `use Gettext` in `html_helpers/0`, the plug and `on_mount` hook `LagrangeConsoleWeb.Locale` (design D2) in the `:browser` pipeline and every `live_session`, the switch in `Layouts.app` and `lang={@locale}` in `Layouts.root` (design D3). Verify S1 to S3. Fault-injection plan: write the choice to the session only, not the cookie; S2 renders English and fails. Oracle: matching `?locale=` with `String.to_existing_atom/1` passes S1 and S2 and raises on `?locale=fr` in S3. {tokens: 60000}
  Fault-injection: apps/lagrange_console/lib/lagrange_console_web/locale.ex -- the `console_locale` cookie is never written; the choice lives in the session only
  Caught-by: apps/lagrange_console/test/lagrange_console_web/locale_test.exs -- monitoring-console/FR-028/S2
  Fault-injection: apps/lagrange_console/lib/lagrange_console_web/locale.ex -- the `on_mount` hook leaves Gettext's locale unset in the LiveView process
  Caught-by: monitoring-console/FR-028/S1
- [x] 1.2 Write `monitoring-console/FR-028/S4` as the existing suite: run `cd apps/lagrange_console && mix test` after 1.1 with no language chosen, and keep every existing assertion green except the empty states task 4.1 rewrites. Fault-injection plan: default the plug to `ru`; the existing English assertions fail. {tokens: 15000}
  Fault-injection: apps/lagrange_console/lib/lagrange_console_web/locale.ex -- the default locale set to `ru`
  Caught-by: apps/lagrange_console/test/lagrange_console_web/overview_test.exs -- monitoring-console/FR-028/S4

## 2. Every string from the catalogue (`monitoring-console/FR-029`)

- [x] 2.1 After 1.1, write `monitoring-console/FR-029/S1` first in `apps/lagrange_console/test/lagrange_console/catalogue_test.exs` (runs `mix gettext.extract --check-up-to-date` in the app with `System.cmd/3`, then reads the Russian file with `Expo.PO.parse_file/1`); red with no catalogue. Then move every visible string of the pages, components, `Waits`, `Figures`, `Catalog` and the error pages into `gettext`, `ngettext` and `pgettext` calls by design D6 and D7, run `mix gettext.extract --merge` for `default.pot`, and write `priv/gettext/ru/LC_MESSAGES/default.po` from Appendix A, converted from ISO 9 to Cyrillic by the table of design D8 with a one-off script that skips `%{...}` (the script is not committed). In the same commit add the `text: [allow:]` entry of design D8 to `.gatehouse.exs`. Verify S1 and `mix gatehouse.step text`. Fault-injection plan: delete one msgstr of the Russian file; S1 names it. Oracle: a check that only counts entries passes with a msgstr left empty. {tokens: 150000}
  Fault-injection: apps/lagrange_console/priv/gettext/ru/LC_MESSAGES/default.po -- the msgstr of "Nothing is waiting for an answer. That is good: no work is held up." emptied
  Caught-by: apps/lagrange_console/test/lagrange_console/catalogue_test.exs -- monitoring-console/FR-029/S1
  Fault-injection: apps/lagrange_console/lib/lagrange_console_web/live/gates_live.ex -- a new `gettext("Slowest step")` call added with no extract run
  Caught-by: monitoring-console/FR-029/S1
- [x] 2.2 Write `monitoring-console/FR-029/S3` first in `apps/lagrange_console/test/lagrange_console/russian_text_allowance_test.exs`: copy the repository's `.gatehouse.exs` into a `git init` temporary directory, write the four files (the Cyrillic line written as `\u` escapes in the test source, so the test file holds no Cyrillic), run `Gatehouse.Text.findings/1` and keep only findings under `apps/lagrange_console`. Red before the `.gatehouse.exs` entry of 2.1. Verify S3. Fault-injection plan: widen the entry to `apps/lagrange_console/**`; S3 fails on the three files it must name. Oracle: an entry `apps/*/priv/gettext/ru/LC_MESSAGES/*.po` passes S3 but allows every app; the test also writes `apps/other_app/priv/gettext/ru/LC_MESSAGES/default.po` and expects it named. {tokens: 30000}
  Fault-injection: .gatehouse.exs -- the console entry widened to `apps/lagrange_console/**`
  Caught-by: apps/lagrange_console/test/lagrange_console/russian_text_allowance_test.exs -- monitoring-console/FR-029/S3
  Fault-injection: .gatehouse.exs -- the console entry written as `apps/*/priv/gettext/ru/LC_MESSAGES/*.po`
  Caught-by: monitoring-console/FR-029/S3
- [x] 2.3 After 2.1, write `monitoring-console/FR-029/S2` first in `apps/lagrange_console/test/lagrange_console_web/russian_pages_test.exs` with fixtures that fill every panel and with none. The backend's `handle_missing_translation/5` and `handle_missing_plural_translation/7` emit `[:lagrange_console, :gettext, :missing]` telemetry, which the test collects across the LiveView processes; the test also reads every English msgid whose Russian msgstr differs and asserts no rendered text node equals one. Verify S2. Fault-injection plan: leave one heading as a literal in `machines_live.ex`; S2 names it. Oracle: checking only the first render passes while the connected render is English (the fault of 1.1's second line). {tokens: 60000}
  Fault-injection: apps/lagrange_console/lib/lagrange_console_web/live/machines_live.ex -- "Disk used per mount" left as a literal
  Caught-by: apps/lagrange_console/test/lagrange_console_web/russian_pages_test.exs -- monitoring-console/FR-029/S2
  Fault-injection: apps/lagrange_console/lib/lagrange_console_web/components/chart.ex -- the `chart-load` payload sent without `words`
  Caught-by: monitoring-console/FR-029/S2

## 3. Dates, numbers and counts (`monitoring-console/FR-030`)

- [x] 3.1 Write `monitoring-console/FR-030/S1` and `S2` first in `apps/lagrange_console/test/lagrange_console_web/format_test.exs`, the Russian expectations read from the catalogue with `Gettext.with_locale/3` or written as `\u` escapes; red with no `LagrangeConsoleWeb.Format`. Then add the module by design D4 and switch every caller to it (`Waits.age/1`, `Figures.gb/1`, `Figures.percent/1`, the `Parts` helpers, the pages' `secs`, `minutes`, `usd` and `ratio`, every `Calendar.strftime` in a template). Verify S1, S2 and the console suite. Fault-injection plan: pass the fractional count unchanged to `ngettext`; `1,5` takes the "one" form and S1 fails. Oracle: a plural rule by `n % 10` alone gets 11 wrong. {tokens: 50000}
  Fault-injection: apps/lagrange_console/lib/lagrange_console_web/format.ex -- `round(n)` passed to `ngettext` for a fractional duration
  Caught-by: apps/lagrange_console/test/lagrange_console_web/format_test.exs -- monitoring-console/FR-030/S1
  Fault-injection: apps/lagrange_console/lib/lagrange_console_web/format.ex -- the month taken from `Calendar.strftime(at, "%b")`
  Caught-by: monitoring-console/FR-030/S2
- [x] 3.2 Write `monitoring-console/FR-030/S3` first in `apps/lagrange_console/test/lagrange_console_web/chart_test.exs` (reads the script file); red on the base, whose script holds `"estimate, tokens (log)"` and `toLocaleString(undefined`. Then pass `words` in `Chart.plot/1`'s `data-plot` and the `chart-load` event, and make `console.js` read them and format with `Intl` for `document.documentElement.lang` (design D5). Verify S3 and `monitoring-console/FR-006`'s chart tests. Fault-injection plan: keep `toLocaleString(undefined` in the line chart's number format; S3 fails. {tokens: 35000}
  Fault-injection: apps/lagrange_console/priv/static/assets/console.js -- the gantt tooltip keeps the literal " · critical path"
  Caught-by: monitoring-console/FR-030/S3
  Fault-injection: apps/lagrange_console/priv/static/assets/console.js -- the number format written with `toLocaleString(undefined`
  Caught-by: apps/lagrange_console/test/lagrange_console_web/chart_test.exs -- "the chart script holds no English word and no browser locale"

## 4. The console explains itself (`monitoring-console/FR-031`)

- [x] 4.1 Write `monitoring-console/FR-031/S1` and `S2` first in `apps/lagrange_console/test/lagrange_console_web/explanations_test.exs`; red with no lead paragraph. Then add the `lead` slot to `Layouts.app`, the lead of each page, the `.hint` of each KPI, tile, catalogue row and chart panel, and the rewritten empty states, all from Appendix A, with `.lead` and `.hint` styles in `priv/static/assets/console.css`; update the existing assertions on the rewritten empty states. Verify S1, S2 and the console suite. Fault-injection plan: drop the hint of the Gates page's "Failures caught alone"; S1 names the tile. Oracle: counting hints per page instead of per tile passes a page with two hints on one tile and none on another. {tokens: 70000}
  Fault-injection: apps/lagrange_console/lib/lagrange_console_web/live/gates_live.ex -- the hint of "Failures caught alone" removed
  Caught-by: monitoring-console/FR-031/S1
  Fault-injection: apps/lagrange_console/lib/lagrange_console_web/live/overview_live.ex -- the empty land queue keeps "Nothing queued."
  Caught-by: apps/lagrange_console/test/lagrange_console_web/explanations_test.exs -- monitoring-console/FR-031/S2
- [x] 4.2 Write `monitoring-console/FR-031/S3` first in `apps/lagrange_console/test/lagrange_console/catalogue_test.exs`, the jargon list written as `\u` escapes; it passes on the catalogue of 2.1. Then open every page in Russian and in English at 1280 px and 390 px wide (`mix phx.server` in dev with the test fixtures loaded) and fix any label that overflows its tile by CSS, not by shortening the text. Verify S3. Fault-injection plan: put the Cyrillic word for "slot" into one msgstr; S3 names the msgid. {tokens: 30000}
  Fault-injection: apps/lagrange_console/priv/gettext/ru/LC_MESSAGES/default.po -- the msgstr of "warm-slot pool" changed to hold the Cyrillic form of `slot`
  Caught-by: apps/lagrange_console/test/lagrange_console/catalogue_test.exs -- monitoring-console/FR-031/S3

## 5. Gates

- [x] 5.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.step text`, `mix gatehouse.openspec.check` and `openspec validate show-the-console-in-english-or-russian --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}

## 6. The host agent's wider readings (`observability/FR-016`)

- [x] 6.1 Write `observability/FR-016/S4` first in `packages/lagrange_observability/test/lagrange/observability/agent_test.exs`, the `/proc` files passed as the sampler's `proc:` option; red on the base, whose sampler sends no 5 and 15 minute load, mode, memory limit, page cache, process count, network or uptime. Then add them to `Lagrange.Observability.Agent.Sampler`, with `service.version` on the resource. Verify S1 to S4. Fault-injection plan: sum `lo` into `system.network.io`; S4 fails on the receive total. {tokens: 30000}
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/agent/sampler.ex -- `lo` summed into `system.network.io`
  Caught-by: packages/lagrange_observability/test/lagrange/observability/agent_test.exs -- "the agent reports load, CPU modes, memory, processes, network and uptime"

## 7. Back to the prototype's layout (`monitoring-console/FR-031`, `FR-006`, `FR-008`)

- [ ] 7.1 Rewrite `monitoring-console/FR-031/S1` and `S2` in `apps/lagrange_console/test/lagrange_console_web/explanations_test.exs` for tooltips; red while a page holds `p.lead` or `.hint`. Then restore each page's blocks, figures and labels to the console prototype, move each lead and hint text into a `Parts.tip/1` tooltip, draw every chart with the prototype's builders in `console.js` from `data-plot`, take the range from the header for every chart, and write the Russian short. Verify S1, S2, `FR-006/S1` and `S2`, `FR-008` and the console suite. Fault-injection plan: drop the tooltip of the Gates page's "Failures caught alone"; S1 names the tile. {tokens: 200000}

## Appendix A. The catalogue to produce

The English msgids and the Russian msgstrs of
`apps/lagrange_console/priv/gettext/ru/LC_MESSAGES/default.po`, grouped
by the page that shows them first. The Russian is written in ISO 9
transliteration (design D8); task 2.1 converts it to Cyrillic. Where a
literal becomes a gettext call, its msgid is the text below; a msgid not
listed here that extraction finds gets its Russian by the glossary of
design.md, in the same style.

```po
msgid ""
msgstr ""
"Language: ru\n"
"Plural-Forms: nplurals=3; plural=(n%10==1 && n%100 != 11 ? 0 : n%10>=2 && n%10<=4 && (n%100<10||n%100>=20) ? 1 : 2);\n"

# page: shared

msgid "Lagrange Console"
msgstr "Panelʹ nablûdeniâ Lagranž"

msgid "Overview"
msgstr "Obzor"

msgid "Machines"
msgstr "Servery"

msgid "Changes"
msgstr "Dorabotki"

msgid "Gates"
msgstr "Proverki kačestva"

msgid "Waiting"
msgstr "Ždut otveta"

msgid "Spend"
msgstr "Rashody"

msgid "Delivery"
msgstr "Hod rabot"

msgid "Metrics"
msgstr "Pokazateli"

msgid "Pages"
msgstr "Razdely"

msgid "Project"
msgstr "Proekt"

msgid "all projects"
msgstr "vse proekty"

msgid "live"
msgstr "v realʹnom vremeni"

msgid "Language"
msgstr "Âzyk"

msgid "English"
msgstr "Anglijskij"

msgid "Russian"
msgstr "Russkij"

msgid "not collected"
msgstr "poka ne sobiraetsâ"

msgid "The platform does not collect this figure yet. That is not an error: it is planned."
msgstr "Platforma poka ne sobiraet ètot pokazatelʹ. Èto ne ošibka: on zaplanirovan na buduŝee."

msgid "CPU busy"
msgstr "Zagruzka processora"

msgid "How busy the server's processor is; near 100 % for long means work queues up."
msgstr "Naskolʹko zanât processor servera; esli dolgo okolo 100 %, rabota načinaet ždatʹ očeredi."

msgid "Memory used"
msgstr "Zanâtaâ pamâtʹ"

msgid "How much of the server's memory is in use; when it runs out, work slows down or stops."
msgstr "Skolʹko pamâti servera zanâto; kogda ona zakančivaetsâ, rabota zamedlâetsâ ili ostanavlivaetsâ."

msgid "Disk used"
msgstr "Zanâto na diske"

msgid "How much disk space is taken; a full disk stops all work on the server."
msgstr "Skolʹko mesta na diske zanâto; na perepolnennom diske vsâ rabota servera ostanavlivaetsâ."

msgid "Network"
msgstr "Obmen dannymi po seti"

msgid "How much data the server sends and receives each second."
msgstr "Skolʹko dannyh server otpravlâet i polučaet každuû sekundu."

msgid "%{rate} B/s"
msgstr "%{rate} bajt v sekundu"

msgid "last batch %{ago}"
msgstr "poslednie dannye %{ago}"

msgid "details"
msgstr "podrobnee"

msgid "Nothing is running now. That is normal when there is no work for it."
msgstr "Sejčas ničego ne vypolnâetsâ. Esli raboty net, èto normalʹno."

msgid "agents %{names}"
msgstr "programmy sbora dannyh: %{names}"

msgid "warm-slot pool"
msgstr "zapas gotovyh rabočih mest"

msgid "Copies of the project kept built and ready, so work on a task starts at once."
msgstr "Zaranee podgotovlennye kopii proekta, čtoby rabota nad zadačej načinalasʹ srazu, bez ožidaniâ."

msgid "%{count} slot"
msgid_plural "%{count} slots"
msgstr[0] "%{count} rabočee mesto"
msgstr[1] "%{count} rabočih mesta"
msgstr[2] "%{count} rabočih mest"

msgid "no events yet"
msgstr "poka net dannyh"

msgid "%{busy} of %{count} slot"
msgid_plural "%{busy} of %{count} slots"
msgstr[0] "zanâto %{busy} iz %{count} rabočego mesta"
msgstr[1] "zanâto %{busy} iz %{count} rabočih mest"
msgstr[2] "zanâto %{busy} iz %{count} rabočih mest"

msgid "idle"
msgstr "svobodno"

msgid "%{count} running"
msgid_plural "%{count} running"
msgstr[0] "%{count} v rabote"
msgstr[1] "%{count} v rabote"
msgstr[2] "%{count} v rabote"

msgid "+%{count} more running"
msgid_plural "+%{count} more running"
msgstr[0] "i eŝë %{count} v rabote"
msgstr[1] "i eŝë %{count} v rabote"
msgstr[2] "i eŝë %{count} v rabote"

msgid "ends %{when}"
msgstr "zakončitsâ %{when}"

msgid "no expected end"
msgstr "srok okončaniâ neizvesten"

msgid "Nothing is waiting for an answer. That is good: no work is held up."
msgstr "Ničego ne ždët otveta. Èto horošo: nikakaâ rabota ne prostaivaet."

msgid "%{count} person only"
msgstr "%{count} tolʹko dlâ čeloveka"

msgid "%{count} orchestrator can"
msgstr "%{count} možet rešitʹ II-koordinator"

msgid "%{overdue} over %{count} h"
msgid_plural "%{overdue} over %{count} h"
msgstr[0] "%{overdue} ždut dolʹše %{count} časa"
msgstr[1] "%{overdue} ždut dolʹše %{count} časov"
msgstr[2] "%{overdue} ždut dolʹše %{count} časov"

msgid "Median wait, person"
msgstr "Obyčnoe ožidanie otveta čeloveka"

msgid "How long a question that only a person can answer usually waits."
msgstr "Skolʹko obyčno ždët vopros, na kotoryj možet otvetitʹ tolʹko čelovek."

msgid "Median wait, orchestrator"
msgstr "Obyčnoe ožidanie otveta II-koordinatora"

msgid "How long a question the AI coordinator can settle usually waits."
msgstr "Skolʹko obyčno ždët vopros, kotoryj možet rešitʹ II-koordinator."

msgid "Oldest"
msgstr "Dolʹše vseh ždët"

msgid "Kind"
msgstr "Vid"

msgid "n"
msgstr "Skolʹko"

msgid "median"
msgstr "obyčno"

msgid "oldest"
msgstr "dolʹše vseh"

msgid "person"
msgstr "čelovek"

msgid "orch"
msgstr "II"

msgid "Each dot is one open item, placed by how long it waits; the red zone means too long."
msgstr "Každaâ točka označaet odin vopros bez otveta; čem pravee, tem dolʹše on ždët. Krasnaâ zona označaet sliškom dolgoe ožidanie."

msgid "1m"
msgstr "1 minuta"

msgid "1h"
msgstr "1 čas"

msgid "6h"
msgstr "6 časov"

msgid "1d"
msgstr "1 denʹ"

msgid "7d"
msgstr "7 dnej"

msgid "14d"
msgstr "14 dnej"

msgid "30d"
msgstr "30 dnej"

msgid "landing"
msgstr "prinimaetsâ"

msgid "at %{step}"
msgstr "ètap: %{step}"

msgid "nothing landing"
msgstr "sejčas ničego ne prinimaetsâ"

msgid "Next batch · collecting"
msgstr "Sleduûŝaâ partiâ nabiraetsâ"

msgid "%{count} collecting for the next batch"
msgid_plural "%{count} collecting for the next batch"
msgstr[0] "%{count} izmenenie ždët sleduûŝej partii"
msgstr[1] "%{count} izmeneniâ ždut sleduûŝej partii"
msgstr[2] "%{count} izmenenij ždut sleduûŝej partii"

msgid "Cheap checks"
msgstr "Bystrye proverki"

msgid "Recent"
msgstr "Nedavno prinâtye"

msgid "never reported"
msgstr "ni razu ne vyhodil na svâzʹ"

msgid "online"
msgstr "na svâzi"

msgid "late"
msgstr "dannye zapazdyvaût"

msgid "offline"
msgstr "ne na svâzi"

msgid "loop"
msgstr "avtomatičeskaâ rabota"

msgid "orchestrator"
msgstr "II-koordinator"

msgid "heavy-run seat"
msgstr "mesto dlâ bolʹših proverok"

msgid "deployer"
msgstr "vypusk versij"

msgid "overdue"
msgstr "prosročeno"

msgid "in %{count} min"
msgid_plural "in %{count} min"
msgstr[0] "čerez %{count} minutu"
msgstr[1] "čerez %{count} minuty"
msgstr[2] "čerez %{count} minut"

msgid "in %{hours} h"
msgstr "čerez %{hours} časa"

msgid "%{age} ago"
msgstr "%{age} nazad"

msgid "Range"
msgstr "Period"

msgid "No measurements in this period. The server may have been off or not sending data; if it should be running, take a look."
msgstr "Za ètot period izmerenij net. Vozmožno, server byl vyklûčen ili ne prisylal dannye; esli on dolžen rabotatʹ, stoit proveritʹ."

msgid "GB"
msgstr "GB"

msgid "%{count} min"
msgid_plural "%{count} min"
msgstr[0] "%{count} minuta"
msgstr[1] "%{count} minuty"
msgstr[2] "%{count} minut"

msgid "%{count} h"
msgid_plural "%{count} h"
msgstr[0] "%{count} čas"
msgstr[1] "%{count} časa"
msgstr[2] "%{count} časov"

msgid "%{days} d"
msgstr "%{days} dnâ"

msgid "%{count} s"
msgid_plural "%{count} s"
msgstr[0] "%{count} sekunda"
msgstr[1] "%{count} sekundy"
msgstr[2] "%{count} sekund"

msgid "%{amount} s"
msgstr "%{amount} sekundy"

msgid "%{amount} h"
msgstr "%{amount} časa"

msgid "%{amount} GB"
msgstr "%{amount} GB"

msgid "%{amount} MB"
msgstr "%{amount} MB"

msgid "$%{amount}"
msgstr "%{amount} dollara"

msgid "%{amount} token"
msgid_plural "%{amount} tokens"
msgstr[0] "%{amount} edinica raboty II"
msgstr[1] "%{amount} edinicy raboty II"
msgstr[2] "%{amount} edinic raboty II"

msgid "%{month} %{day} %{time}"
msgstr "%{day} %{month}, %{time}"

msgid "%{month} %{day}"
msgstr "%{day} %{month}"

msgid "Jan"
msgstr "ânvarâ"

msgid "Feb"
msgstr "fevralâ"

msgid "Mar"
msgstr "marta"

msgid "Apr"
msgstr "aprelâ"

msgid "May"
msgstr "maâ"

msgid "Jun"
msgstr "iûnâ"

msgid "Jul"
msgstr "iûlâ"

msgid "Aug"
msgstr "avgusta"

msgid "Sep"
msgstr "sentâbrâ"

msgid "Oct"
msgstr "oktâbrâ"

msgid "Nov"
msgstr "noâbrâ"

msgid "Dec"
msgstr "dekabrâ"

msgid "all"
msgstr "vse"

# page: errors

msgid "Not Found"
msgstr "Stranica ne najdena"

msgid "There is no page at this address. Check the address, or open the overview."
msgstr "Po ètomu adresu stranicy net. Proverʹte adres ili otkrojte obzor."

msgid "Internal Server Error"
msgstr "Čto-to pošlo ne tak"

msgid "Something went wrong on the console's side. Try again in a minute; if it repeats, tell the team."
msgstr "Čto-to pošlo ne tak na storone paneli. Poprobujte eŝë raz čerez minutu; esli ošibka povtoritsâ, soobŝite komande."

# page: overview

msgid "What is happening right now: which servers work, what each is busy with, what waits for a decision and what is about to join the main version of the product. Start the day here; a red figure means something waits too long."
msgstr "Čto proishodit prâmo sejčas: kakie servery rabotaût, čem zanât každyj iz nih, čto ždët rešeniâ i čto vot-vot vojdët v osnovnuû versiû produkta. Načinajte denʹ s ètoj stranicy: krasnaâ cifra označaet, čto čto-to ždët sliškom dolgo."

msgid "Running now"
msgstr "Vypolnâetsâ sejčas"

msgid "How many tasks and quality checks are under way at this moment."
msgstr "Skolʹko zadač i proverok kačestva idët v ètu minutu."

msgid "%{tasks} tasks · %{checks} checks"
msgstr "zadač: %{tasks} · proverok: %{checks}"

msgid "%{count} by subagents"
msgstr "iz nih u vspomogatelʹnyh II-pomoŝnikov: %{count}"

msgid "Questions and pauses that hold work until someone answers; red when one waits too long."
msgstr "Voprosy i pauzy, kotorye zaderživaût rabotu do otveta; cifra krasnaâ, esli čto-to ždët sliškom dolgo."

msgid "%{person} person only · oldest %{age}"
msgstr "tolʹko dlâ čeloveka: %{person} · dolʹše vseh ždët %{age}"

msgid "Landing"
msgstr "Prinâtie v osnovnuû versiû"

msgid "Changes in their last check before they join the main version of the product."
msgstr "Izmeneniâ, kotorye prohodât poslednûû proverku pered vhodom v osnovnuû versiû produkta."

msgid "%{count} in proof"
msgstr "na poslednej proverke: %{count}"

msgid "%{count} collecting"
msgstr "ždut sleduûŝej partii: %{count}"

msgid "Machines and what runs on them"
msgstr "Servery i rabota na nih"

msgid "machine › loop, orchestrator, seat or deployer › running work, soonest end first"
msgstr "server › kto na nëm rabotaet › čto vypolnâetsâ; pervym to, čto skoro zakončitsâ"

msgid "one queue per repo"
msgstr "u každogo proekta svoâ očeredʹ"

msgid "Nothing is queued to join the main version. That is normal between batches of work."
msgstr "Sejčas ničego ne stoit v očeredi na prinâtie v osnovnuû versiû. Meždu partiâmi raboty èto obyčno."

msgid "Waiting for an answer"
msgstr "Voprosy, kotorye ždut otveta"

msgid "each dot is one open item, by age"
msgstr "každaâ točka označaet odin vopros bez otveta"

msgid "all %{count}"
msgstr "vse %{count}"

msgid "Work over time"
msgstr "Hod raboty za poslednie časy"

msgid "a lane per run, by machine and actor; the dashed part is the expected end left"
msgstr "po stroke na každuû rabotu; punktir pokazyvaet, skolʹko ostalosʹ do ožidaemogo okončaniâ"

msgid "Window"
msgstr "Period"

msgid "%{count}h"
msgid_plural "%{count}h"
msgstr[0] "%{count} čas"
msgstr[1] "%{count} časa"
msgstr[2] "%{count} časov"

msgid "%{label} · started %{time}"
msgstr "%{label} · načato v %{time}"

msgid "No work ran in this period. Either nothing was planned or work is paused; the Waiting page shows what holds it."
msgstr "Za ètot period rabota ne šla. Libo ničego ne bylo zaplanirovano, libo rabota na pauze; čto eë deržit, vidno v razdele «Ždut otveta»."

msgid "CPU busy %, %{machine}"
msgstr "Zagruzka processora, %, %{machine}"

msgid "Memory used, %{machine}"
msgstr "Zanâtaâ pamâtʹ, %{machine}"

msgid "Deploys"
msgstr "Vypuski novyh versij"

msgid "last per target"
msgstr "poslednij vypusk na každoj ploŝadke"

msgid "When a new version of the product was last released to each place it runs."
msgstr "Kogda novaâ versiâ produkta poslednij raz vypuskalasʹ na každuû ploŝadku, gde on rabotaet."

# page: machines

msgid "Each server the platform works on, how busy it is and how soon its disk fills. An overloaded or nearly full server slows every task on it, so trouble shows here before it costs time."
msgstr "Každyj server, na kotorom rabotaet platforma: naskolʹko on zagružen i kogda zakončitsâ mesto na diske. Peregružennyj ili perepolnennyj server zamedlâet vsû rabotu na nëm, poètomu zdesʹ nepoladki vidny ranʹše, čem načnut otnimatʹ vremâ."

msgid "No server works on this project yet. Choose all projects to see every server."
msgstr "Nad ètim proektom poka ne rabotaet ni odin server. Vyberite «vse proekty», čtoby uvidetʹ vse servery."

msgid "Enrolled for %{owner}. No record has arrived, so there is no load, disk or work to show. If this server should be running, check that its data collection program is on."
msgstr "Server podklûčën dlâ %{owner}, no eŝë ne prislal ni odnoj zapisi, poètomu nagruzku, disk i rabotu pokazatʹ nelʹzâ. Esli server dolžen rabotatʹ, proverʹte, zapuŝena li na nëm programma sbora dannyh."

msgid "enrolled as %{kind}"
msgstr "podklûčën kak %{kind}"

msgid "cores"
msgstr "âder processora"

msgid "OS"
msgstr "operacionnaâ sistema"

msgid "RAM"
msgstr "operativnaâ pamâtʹ"

msgid "up"
msgstr "rabotaet bez perezapuska"

msgid "agent"
msgstr "programma sbora dannyh"

msgid "Disk used per mount"
msgstr "Zanâtoe mesto na každom diske"

msgid "days until full at the last 7 days' rate"
msgstr "čerez skolʹko dnej disk zapolnitsâ, esli rashod budet kak za poslednie 7 dnej"

msgid "%{amount} used"
msgstr "zanâto %{amount}"

msgid "%{amount} free"
msgstr "svobodno %{amount}"

msgid "not filling"
msgstr "ne zapolnâetsâ"

msgid "full in about %{count} day"
msgid_plural "full in about %{count} days"
msgstr[0] "zapolnitsâ primerno čerez %{count} denʹ"
msgstr[1] "zapolnitsâ primerno čerez %{count} dnâ"
msgstr[2] "zapolnitsâ primerno čerez %{count} dnej"

msgid "CPU busy %, all cores = 100 %"
msgstr "Zagruzka processora, %; vse âdra vmeste daût 100 %"

msgid "CPU busy % by mode"
msgstr "Zagruzka processora po vidam raboty"

msgid "Load against %{cores}"
msgstr "Nagruzka v sravnenii s čislom âder (%{cores})"

msgid "%{count} core"
msgid_plural "%{count} cores"
msgstr[0] "%{count} âdro"
msgstr[1] "%{count} âdra"
msgstr[2] "%{count} âder"

msgid "How many tasks wanted the processor at once, against how many it can run; above that, work waits."
msgstr "Skolʹko zadač odnovremenno ždali processor v sravnenii s tem, skolʹko on možet vypolnâtʹ; esli bolʹše, rabota ždët."

msgid "Page cache"
msgstr "Pamâtʹ pod kopii fajlov"

msgid "BEAM run queue"
msgstr "Očeredʹ zadač platformy"

msgid "Work waiting inside the platform for its turn; a growing queue means the platform falls behind."
msgstr "Rabota vnutri platformy, kotoraâ ždët svoej očeredi; esli očeredʹ rastët, platforma ne uspevaet."

msgid "BEAM processes"
msgstr "Vnutrennie processy platformy"

msgid "soonest end first"
msgstr "pervym to, čto skoro zakončitsâ"

msgid "Busy hours, last 4 weeks"
msgstr "Časy naibolʹšej nagruzki za 4 nedeli"

msgid "Work on this machine"
msgstr "Rabota na ètom servere"

msgid "last 8 hours"
msgstr "za poslednie 8 časov"

# page: waiting

msgid "Questions and pauses that stop work until someone answers. Some only a person can answer; the AI coordinator can settle the rest. The longer an item waits, the longer the work behind it stands still."
msgstr "Voprosy i pauzy, iz-za kotoryh rabota stoit, poka kto-nibudʹ ne otvetit. Na odni možet otvetitʹ tolʹko čelovek, drugie možet rešitʹ II-koordinator. Čem dolʹše vopros ždët otveta, tem dolʹše prostaivaet rabota za nim."

msgid "person only"
msgstr "tolʹko čelovek"

msgid "orchestrator can"
msgstr "možet II-koordinator"

msgid "under 1 h"
msgstr "menʹše časa"

msgid "1 to 6 h"
msgstr "ot 1 do 6 časov"

msgid "6 to 24 h"
msgstr "ot 6 do 24 časov"

msgid "1 to 3 d"
msgstr "ot 1 do 3 dnej"

msgid "over 3 d"
msgstr "bolʹše 3 dnej"

msgid "hold"
msgstr "pauza"

msgid "ask"
msgstr "vopros"

msgid "item"
msgstr "punkt na rassmotrenii"

msgid "Who can answer, and how long it waits"
msgstr "Kto možet otvetitʹ i skolʹko uže ždët"

msgid "each dot is one open item"
msgstr "každaâ točka označaet odin vopros bez otveta"

msgid "Time to answer, last %{count} day"
msgid_plural "Time to answer, last %{count} days"
msgstr[0] "Vremâ do otveta za poslednij %{count} denʹ"
msgstr[1] "Vremâ do otveta za poslednie %{count} dnâ"
msgstr[2] "Vremâ do otveta za poslednie %{count} dnej"

msgid "decided items, p50 solid, p90 faded"
msgstr "rešënnye voprosy: ârkaâ otmetka pokazyvaet obyčnoe vremâ otveta, blednaâ pokazyvaet vremâ, za kotoroe otvetili na 9 iz 10"

msgid "Day"
msgstr "Denʹ"

msgid "who"
msgstr "kto"

msgid "p50"
msgstr "obyčno"

msgid "p90"
msgstr "9 iz 10"

msgid "No question has been answered in this period yet, so there is no answer time to show."
msgstr "Za ètot period eŝë ni na odin vopros ne otvetili, poètomu pokazatʹ vremâ otveta nelʹzâ."

msgid "Age now, by who can answer"
msgstr "Skolʹko ždut sejčas, po tomu, kto možet otvetitʹ"

msgid "Opened per day, by kind"
msgstr "Novye voprosy i pauzy po dnâm"

msgid "last %{count} day"
msgid_plural "last %{count} days"
msgstr[0] "za poslednij %{count} denʹ"
msgstr[1] "za poslednie %{count} dnâ"
msgstr[2] "za poslednie %{count} dnej"

msgid "%{day}: %{count} opened"
msgstr "%{day}: novyh %{count}"

msgid "Nothing new was opened in the last %{count} day. That is good: work went on without stops."
msgid_plural "Nothing new was opened in the last %{count} days. That is good: work went on without stops."
msgstr[0] "Za poslednij %{count} denʹ ne poâvilosʹ ni odnogo novogo voprosa ili pauzy. Èto horošo: rabota šla bez ostanovok."
msgstr[1] "Za poslednie %{count} dnâ ne poâvilosʹ ni odnogo novogo voprosa ili pauzy. Èto horošo: rabota šla bez ostanovok."
msgstr[2] "Za poslednie %{count} dnej ne poâvilosʹ ni odnogo novogo voprosa ili pauzy. Èto horošo: rabota šla bez ostanovok."

msgid "Who"
msgstr "Kto"

msgid "next:"
msgstr "čto sdelatʹ:"

# page: changes

msgid "Every planned improvement of the product, its state and when it is forecast to be finished. The forecast compares what each improvement has cost so far with its estimate, so a plan that runs over shows early."
msgstr "Vse zaplanirovannye dorabotki produkta: v kakom oni sostoânii i kogda, po prognozu, budut gotovy. Prognoz sravnivaet, vo čto dorabotka uže obošlasʹ, s eë ocenkoj, poètomu otstavanie ot plana vidno zaranee."

msgid "change"
msgid_plural "changes"
msgstr[0] "dorabotka"
msgstr[1] "dorabotki"
msgstr[2] "dorabotok"

msgid "draft"
msgstr "černovik"

msgid "approved"
msgstr "odobrena"

msgid "in-progress"
msgstr "v rabote"

msgid "verified"
msgstr "proverena"

msgid "archived"
msgstr "zaveršena"

msgid "done"
msgstr "gotova"

msgid "in progress"
msgstr "v rabote"

msgid "forecast"
msgstr "prognoz"

msgid "platform"
msgstr "platforma"

msgid "product"
msgstr "produkt"

msgid "process"
msgstr "process"

msgid "Tasks"
msgstr "Zadači"

msgid "Actual / estimate"
msgstr "Fakt k ocenke"

msgid "How the real cost compares with the estimate; above ×1.25 the plan runs over."
msgstr "Vo skolʹko raz faktičeskie zatraty bolʹše ocenki; vyše ×1,25 plan zametno prevyšen."

msgid "no pace measured"
msgstr "skorostʹ eŝë ne izmerena"

msgid "%{amount} token a change-day"
msgid_plural "%{amount} tokens a change-day"
msgstr[0] "%{amount} edinica raboty II v denʹ na odnu dorabotku"
msgstr[1] "%{amount} edinicy raboty II v denʹ na odnu dorabotku"
msgstr[2] "%{amount} edinic raboty II v denʹ na odnu dorabotku"

msgid "Last forecast end"
msgstr "Prognoz okončaniâ vseh rabot"

msgid "Schedule"
msgstr "Grafik"

msgid "bars by forecast date; red is each repository's critical path, the chain that sets its last end"
msgstr "polosy po prognozu srokov; krasnym vydelena cepočka dorabotok, ot kotoroj zavisit srok okončaniâ"

msgid "The forecast takes each improvement's estimate, corrects it by how far this project's estimates have been off so far, and subtracts what is already spent. The work left is turned into days at the project's pace of the last 14 days. An improvement that waits for others starts when the last of them ends."
msgstr "Prognoz berët ocenku každoj dorabotki, popravlâet eë na to, naskolʹko ocenki ètogo proekta rashodilisʹ s faktom ranʹše, i vyčitaet uže potračennoe. Ostavšaâsâ rabota perevoditsâ v dni po skorosti proekta za poslednie 14 dnej. Dorabotka, kotoraâ ždët drugie, načnëtsâ, kogda zakončitsâ poslednââ iz nih."

msgid "schedule of %{repo}"
msgstr "grafik proekta %{repo}"

msgid "dependencies of %{repo}"
msgstr "zavisimosti v proekte %{repo}"

msgid "No improvement has been reported yet. The plan appears here once the projects send it."
msgstr "Poka ne izvestno ni ob odnoj dorabotke. Plan poâvitsâ zdesʹ, kogda proekty ego prišlût."

msgid "Estimate against actual"
msgstr "Ocenka i fakt"

msgid "finished changes filled, running ones projected and hollow; the line is equal"
msgstr "zakrašennye točki pokazyvaût zaveršënnye dorabotki, pustye pokazyvaût iduŝie po prognozu, a liniâ pokazyvaet ravenstvo fakta i ocenki"

msgid "No improvement has used AI work yet, so estimates cannot be compared with actual cost."
msgstr "Poka ni odna dorabotka ne potrebovala raboty II, poètomu sravnitʹ ocenki s faktom nelʹzâ."

msgid "estimate against actual tokens"
msgstr "ocenka i faktičeskij obʺëm raboty II"

msgid "All changes"
msgstr "Vse dorabotki"

msgid "actual to estimate of a running change compares tokens spent with the share of tasks done"
msgstr "dlâ iduŝej dorabotki fakt sravnivaetsâ s dolej uže vypolnennyh zadač"

msgid "Change"
msgstr "Dorabotka"

msgid "Repo"
msgstr "Proekt"

msgid "Level"
msgstr "Urovenʹ"

msgid "Status"
msgstr "Sostoânie"

msgid "Approved by"
msgstr "Kto odobril"

msgid "Estimate"
msgstr "Ocenka"

msgid "Actual"
msgstr "Fakt"

msgid "Act/Est"
msgstr "Fakt k ocenke"

msgid "Forecast end"
msgstr "Prognoz okončaniâ"

msgid "Depends on"
msgstr "Zavisit ot"

msgid "Days"
msgstr "Dnej"

msgid "waiting on"
msgstr "ždët"

msgid "ready"
msgstr "možno načinatʹ"

msgid "stale"
msgstr "davno bez dviženiâ"

# page: gates

msgid "The automatic quality checks every change passes before it is accepted: how long they take, how often they fail and which problems each one finds. Checks that cost much time and catch nothing are the ones to speed up."
msgstr "Avtomatičeskie proverki kačestva, kotorye prohodit každoe izmenenie pered prinâtiem: skolʹko vremeni oni zanimaût, kak často ne prohodât i kakie ošibki nahodit každaâ. Proverki, kotorye dolgo idut i ničego ne nahodât, stoit uskoritʹ."

msgid "Loading the quality checks for this period."
msgstr "Zagružaem proverki kačestva za ètot period."

msgid "Step runs"
msgstr "Zapuskov ètapov"

msgid "How many times a check stage ran in this period."
msgstr "Skolʹko raz za period zapuskalisʹ ètapy proverki."

msgid "Wall time"
msgstr "Obŝee vremâ"

msgid "sum over all steps"
msgstr "summa po vsem ètapam"

msgid "Saved"
msgstr "Sèkonomleno"

msgid "by cache or skip, at each step's median"
msgstr "za sčët prošlyh rezulʹtatov i propuska nenužnyh ètapov"

msgid "Failures caught alone"
msgstr "Ošibki, najdennye tolʹko zdesʹ"

msgid "Problems that only one stage found; a stage that never finds anything alone may not be needed."
msgstr "Ošibki, kotorye našël tolʹko odin ètap; ètap, kotoryj sam ničego ne nahodit, vozmožno, ne nužen."

msgid "Steps"
msgstr "Ètapy proverki"

msgid "per host, by wall time"
msgstr "po serveram, snačala samye dolgie"

msgid "Host"
msgstr "Server"

msgid "Step"
msgstr "Ètap"

msgid "Runs"
msgstr "Zapuski"

msgid "Passed"
msgstr "Projdeno"

msgid "Failed"
msgstr "Ne projdeno"

msgid "Cached"
msgstr "Iz prošlyh rezulʹtatov"

msgid "Unaffected"
msgstr "Ne zatronuto"

msgid "Failure share"
msgstr "Dolâ neprojdennyh"

msgid "From cache"
msgstr "Dolâ iz prošlyh rezulʹtatov"

msgid "Slot wait p50"
msgstr "Obyčnoe ožidanie mesta"

msgid "Run p50"
msgstr "Obyčnaâ dlitelʹnostʹ"

msgid "p95"
msgstr "19 iz 20 ne dolʹše"

msgid "Wall"
msgstr "Vsego vremeni"

msgid "Share of time"
msgstr "Dolâ vremeni"

msgid "CPU"
msgstr "Processor"

msgid "Peak memory"
msgstr "Naibolʹšij rashod pamâti"

msgid "Caught alone"
msgstr "Najdeno tolʹko zdesʹ"

msgid "Time per catch"
msgstr "Vremâ na odnu najdennuû ošibku"

msgid "No quality check ran in this period. That is normal when no work was done; if work was done, the checks may not be reporting."
msgstr "Za ètot period ne prošlo ni odnoj proverki kačestva. Esli raboty ne bylo, èto normalʹno; esli rabota šla, vozmožno, proverki ne peredaût dannye."

msgid "Failed runs"
msgstr "Neprojdennye proverki"

msgid "%{count} · newest first"
msgstr "%{count} · snačala novye"

msgid "No quality check failed in this period. That is good."
msgstr "Za ètot period vse proverki kačestva projdeny. Èto horošo."

msgid "Newer"
msgstr "Novee"

msgid "Older"
msgstr "Starše"

msgid "page %{page} of %{pages}"
msgstr "stranica %{page} iz %{pages}"

# page: spend

msgid "What the AI assistants cost: the volume of their work and its price per subscription, per improvement and per day, and how close each subscription is to its limit. When a subscription runs out, its work stops until the limit resets."
msgstr "Vo čto obhodâtsâ II-pomoŝniki: obʺëm ih raboty i ego stoimostʹ po každoj podpiske, dorabotke i dnû, a takže skolʹko ostalosʹ do predela každoj podpiski. Kogda predel isčerpan, rabota po ètoj podpiske ostanavlivaetsâ do ego obnovleniâ."

msgid "What the AI assistants' work cost in this period."
msgstr "Skolʹko stoila rabota II-pomoŝnikov za ètot period."

msgid "Fullest account"
msgstr "Samaâ zagružennaâ podpiska"

msgid "The subscription closest to its limit; at 100 % its work stops until the limit resets."
msgstr "Podpiska, bliže vseh podošedšaâ k predelu; na 100 % rabota po nej ostanavlivaetsâ do obnovleniâ predela."

msgid "Use of each account's limit"
msgstr "Skolʹko izrashodovano po každoj podpiske"

msgid "shared by all projects"
msgstr "obŝaâ dlâ vseh proektov"

msgid "limit"
msgstr "predel"

msgid "near its limit"
msgstr "počti isčerpana"

msgid "No subscription reports its limit yet, so how much is left is unknown."
msgstr "Ni odna podpiska poka ne soobŝaet svoj predel, poètomu neizvestno, skolʹko ostalosʹ."

msgid "Per account"
msgstr "Po podpiskam"

msgid "Per change"
msgstr "Po dorabotkam"

msgid "Per day"
msgstr "Po dnâm"

msgid "The AI assistants did no work in this period, so there is nothing to pay for."
msgstr "Za ètot period II-pomoŝniki ne rabotali, poètomu platitʹ ne za čto."

msgid "Cost per archived change"
msgstr "Stoimostʹ zaveršënnyh dorabotok"

msgid "dollars and agent hours of its turns"
msgstr "v dollarah i časah raboty II-pomoŝnikov"

msgid "No finished improvement has its cost recorded yet."
msgstr "Poka ni u odnoj zaveršënnoj dorabotki ne zapisana stoimostʹ."

# page: delivery

msgid "How fast approved work reaches the main version of the product, and what slows it down: failed checks, returns for rework and preparation time. These figures show whether the work speeds up or slows down over time."
msgstr "Kak bystro odobrennaâ rabota popadaet v osnovnuû versiû produkta i čto eë zaderživaet: neprojdennye proverki, vozvraty na ispravlenie i vremâ na podgotovku. Po ètim cifram vidno, uskorâetsâ rabota so vremenem ili zamedlâetsâ."

msgid "Loading the events for this period."
msgstr "Zagružaem dannye za ètot period."

msgid "Lead time, approval to landed"
msgstr "Srok ot odobreniâ do prinâtiâ"

msgid "How long approved work usually takes to reach the main version."
msgstr "Skolʹko obyčno prohodit ot odobreniâ raboty do eë prinâtiâ v osnovnuû versiû."

msgid "p90 %{age}"
msgstr "9 iz 10 ne dolʹše %{age}"

msgid "from task_landed events"
msgstr "po zapisâm o prinâtyh zadačah"

msgid "Tasks landed per day"
msgstr "Zadač prinâto v denʹ"

msgid "First pass"
msgstr "S pervogo raza"

msgid "Share of attempts accepted without any rework."
msgstr "Dolâ popytok, prinâtyh bez edinogo ispravleniâ."

msgid "%{count} attempt"
msgid_plural "%{count} attempts"
msgstr[0] "%{count} popytka"
msgstr[1] "%{count} popytki"
msgstr[2] "%{count} popytok"

msgid "Reds that were real"
msgstr "Nastoâŝie ošibki sredi neprojdennyh proverok"

msgid "%{count} red"
msgid_plural "%{count} reds"
msgstr[0] "%{count} neprojdennaâ proverka"
msgstr[1] "%{count} neprojdennye proverki"
msgstr[2] "%{count} neprojdennyh proverok"

msgid "False reds"
msgstr "Ložnye trevogi"

msgid "flaky or overload"
msgstr "slučajnyj sboj ili peregruzka servera"

msgid "Checks that failed through no fault of the work itself; they cost time and nothing more."
msgstr "Proverki, kotorye ne prošli ne po vine samoj raboty; oni otnimaût vremâ, no ničego ne nahodât."

msgid "Train returns per change"
msgstr "Vozvratov na ispravlenie na odnu dorabotku"

msgid "Tokens per landed task"
msgstr "Obʺëm raboty II na odnu prinâtuû zadaču"

msgid "Questions per change"
msgstr "Voprosov na odnu dorabotku"

msgid "SCRs per change"
msgstr "Izmenenij plana na odnu dorabotku"

msgid "and tasks rewritten after start"
msgstr "i zadač, perepisannyh posle načala"

msgid "Lane setup"
msgstr "Podgotovka rabočego mesta"

msgid "lane.new, median"
msgstr "obyčnoe vremâ"

msgid "Compile"
msgstr "Sborka programmy"

msgid "compile step, median"
msgstr "obyčnoe vremâ sborki"

msgid "Reds by cause"
msgstr "Neprojdennye proverki po pričinam"

msgid "per day; flaky = passed on rerun of the same tree"
msgstr "po dnâm; slučajnyj sboj označaet, čto povtornaâ proverka togo že samogo prošla"

msgid "defect"
msgstr "ošibka v rabote"

msgid "flaky"
msgstr "slučajnyj sboj"

msgid "overload"
msgstr "peregruzka servera"

msgid "environment"
msgstr "nepoladka na servere"

msgid "drift"
msgstr "smena instrumentov"

msgid "lost"
msgstr "rezulʹtat poterân"

msgid "reds per day by cause"
msgstr "neprojdennye proverki po dnâm i pričinam"

msgid "No check failed in this period. That is good."
msgstr "Za ètot period vse proverki projdeny. Èto horošo."

msgid "Tokens by model"
msgstr "Obʺëm raboty II po modelâm"

msgid "per day, from agent usage"
msgstr "po dnâm, po učëtu raboty II-pomoŝnikov"

msgid "tokens per day by model"
msgstr "obʺëm raboty II po dnâm i modelâm"

msgid "The AI assistants did no recorded work in this period."
msgstr "Za ètot period rabota II-pomoŝnikov ne zapisana."

msgid "Lane setup and compile"
msgstr "Podgotovka rabočego mesta i sborka"

msgid "setup = worktree, deps and _build copy, session hook; compile from the compile step"
msgstr "podgotovka označaet kopiû proekta so vsem nužnym dlâ raboty; sborka označaet vremâ sborki programmy"

msgid "Lane setup p50"
msgstr "Podgotovka, obyčno"

msgid "Compile p50"
msgstr "Sborka, obyčno"

msgid "changes with a landed task"
msgstr "dorabotki, u kotoryh estʹ prinâtye zadači"

msgid "No task was accepted into the main version in this period. If work was under way, it may be waiting; see the Waiting page."
msgstr "Za ètot period ni odna zadača ne prinâta v osnovnuû versiû. Esli rabota šla, vozmožno, ona čego-to ždët; zaglânite v razdel «Ždut otveta»."

msgid "Landed"
msgstr "Prinâto"

msgid "Lead time"
msgstr "Srok"

msgid "Returns"
msgstr "Vozvraty"

msgid "max %{count}"
msgstr "naibolʹšee %{count}"

# page: metrics

msgid "Every figure the platform can record, where it comes from and when it was last recorded. A figure marked as not collected is planned but not gathered yet; that is not an error."
msgstr "Vse pokazateli, kotorye umeet zapisyvatʹ platforma: otkuda každyj berëtsâ i kogda byl zapisan v poslednij raz. Pometka «poka ne sobiraetsâ» označaet, čto pokazatelʹ zaplanirovan, no eŝë ne sobiraetsâ; èto ne ošibka."

msgid "What the platform records"
msgstr "Čto zapisyvaet platforma"

msgid "each figure's source, last record and records in the range"
msgstr "otkuda berëtsâ každyj pokazatelʹ, kogda zapisan poslednij raz i skolʹko zapisej za period"

msgid "Figure"
msgstr "Pokazatelʹ"

msgid "Recorded as"
msgstr "Kak zapisyvaetsâ"

msgid "Source"
msgstr "Istočnik"

msgid "Last record"
msgstr "Poslednââ zapisʹ"

msgid "Records"
msgstr "Zapisej"

msgid "metric"
msgstr "izmerenie"

msgid "event"
msgstr "sobytie"

msgid "state"
msgstr "sostoânie"

msgctxt "area"
msgid "machines"
msgstr "servery"

msgctxt "area"
msgid "work"
msgstr "rabota"

msgctxt "area"
msgid "checks"
msgstr "proverki kačestva"

msgctxt "area"
msgid "landing"
msgstr "prinâtie v osnovnuû versiû"

msgctxt "area"
msgid "deploy"
msgstr "vypusk versij"

msgctxt "area"
msgid "waiting"
msgstr "ožidanie otveta"

msgctxt "area"
msgid "spend"
msgstr "rashody"

msgctxt "area"
msgid "OpenSpec"
msgstr "plany dorabotok"

msgctxt "area"
msgid "platform"
msgstr "platforma"

msgid "host agent"
msgstr "programma sbora dannyh na servere"

msgid "loop state reporter"
msgstr "otčëty avtomatičeskoj raboty"

msgid "not reported yet"
msgstr "poka ne peredaëtsâ"

msgid "gatehouse events"
msgstr "zapisi proverok kačestva"

msgid "loop events"
msgstr "zapisi avtomatičeskoj raboty"

msgid "node telemetry"
msgstr "dannye o rabote platformy"

msgid "Cores"
msgstr "Âdra processora"

msgid "How many tasks the processor can run at the same time."
msgstr "Skolʹko zadač processor možet vypolnâtʹ odnovremenno."

msgid "Load average"
msgstr "Srednââ nagruzka"

msgid "How many tasks wanted the processor at once, averaged over a minute."
msgstr "Skolʹko zadač odnovremenno ždali processor, v srednem za minutu."

msgid "Disk use"
msgstr "Zanâtoe mesto na diske"

msgid "How much disk space is taken."
msgstr "Skolʹko mesta na diske zanâto."

msgid "Disk size"
msgstr "Obʺëm diska"

msgid "How large each disk is."
msgstr "Kakov obʺëm každogo diska."

msgid "Task runs"
msgstr "Rabota nad zadačami"

msgid "Each piece of work an AI assistant does on a task."
msgstr "Každyj otrezok raboty II-pomoŝnika nad zadačej."

msgid "Gate runs"
msgstr "Proverki kačestva"

msgid "Each quality check, while it runs and with its result."
msgstr "Každaâ proverka kačestva, poka ona idët, i eë itog."

msgid "Subagent runs"
msgstr "Rabota vspomogatelʹnyh II-pomoŝnikov"

msgid "Each piece of work of a helper AI assistant."
msgstr "Každyj otrezok raboty vspomogatelʹnogo II-pomoŝnika."

msgid "Heavy-run seat runs"
msgstr "Bolʹšie proverki"

msgid "Each large check on the server kept for them."
msgstr "Každaâ bolʹšaâ proverka na vydelennom dlâ nih servere."

msgid "Loop slots"
msgstr "Rabočie mesta"

msgid "How many workplaces each project has for work side by side."
msgstr "Skolʹko rabočih mest u každogo proekta dlâ parallelʹnoj raboty."

msgid "Gate steps"
msgstr "Ètapy proverok"

msgid "Each stage of a quality check with its result and time."
msgstr "Každyj ètap proverki kačestva s rezulʹtatom i vremenem."

msgid "Step flakes"
msgstr "Slučajnye sboi ètapov"

msgid "Stages that failed once and passed when repeated."
msgstr "Ètapy, kotorye ne prošli, a pri povtore prošli."

msgid "Seat medians"
msgstr "Obyčnaâ dlitelʹnostʹ bolʹših proverok"

msgid "The usual length of each large check, used for forecasts."
msgstr "Obyčnaâ dlitelʹnostʹ každoj bolʹšoj proverki; po nej stroâtsâ prognozy."

msgid "Land queue"
msgstr "Očeredʹ na prinâtie"

msgid "Changes waiting to join the main version."
msgstr "Izmeneniâ, kotorye ždut prinâtiâ v osnovnuû versiû."

msgid "Holds"
msgstr "Pauzy"

msgid "Pauses that stop work on an improvement."
msgstr "Pauzy, kotorye ostanavlivaût rabotu nad dorabotkoj."

msgid "Asks"
msgstr "Voprosy"

msgid "Questions that wait for an answer."
msgstr "Voprosy, kotorye ždut otveta."

msgid "Items"
msgstr "Punkty na rassmotrenii"

msgid "Points that wait for a decision."
msgstr "Punkty, kotorye ždut rešeniâ."

msgid "Agent turns"
msgstr "Šagi II-pomoŝnikov"

msgid "Each step of an AI assistant, with its volume of work and cost."
msgstr "Každyj šag II-pomoŝnika s obʺëmom raboty i stoimostʹû."

msgid "Task outcomes"
msgstr "Itogi zadač"

msgid "How each task ended."
msgstr "Čem zakončilasʹ každaâ zadača."

msgid "Account limits"
msgstr "Predely podpisok"

msgid "How much of each subscription's limit is used."
msgstr "Kakaâ častʹ predela každoj podpiski izrashodovana."

msgid "Each planned improvement and its state."
msgstr "Každaâ zaplanirovannaâ dorabotka i eë sostoânie."

msgid "Each release of a new version."
msgstr "Každyj vypusk novoj versii."

# page: js

msgid "estimate, tokens (log)"
msgstr "ocenka, edinicy raboty II (logarifmičeskaâ škala)"

msgid "actual, tokens (log)"
msgstr "fakt, edinicy raboty II (logarifmičeskaâ škala)"

msgid "estimate"
msgstr "ocenka"

msgid "actual"
msgstr "fakt"

msgid "projected"
msgstr "prognoz"

msgid "critical path"
msgstr "opredelâet srok"

msgid "waits on an unfinished change"
msgstr "ždët nezaveršënnuû dorabotku"

msgid "now"
msgstr "sejčas"

msgid "running"
msgstr "v rabote"
```
