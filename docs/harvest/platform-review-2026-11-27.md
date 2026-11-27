# Ревью качества кода платформы Lagrange — 2026-11-27

Только чтение, ничего не правилось и не запускалось. 9 параллельных ревьюеров по группам пакетов + сквозной проход; ключевые находки перепроверены вручную (помечены ✅). «(вывод)» — следует из чтения кода, не воспроизведено.

## 0. Цифры

| | |
|---|---|
| lib (.ex/.heex) | 336k строк, 2253 файла, 206 mix-задач |
| тесты | 275k строк |
| документация в lib | ~45k строк `@doc/@moduledoc`, ~9.5k строк `#`-комментариев, ~570 `# ⚠️` (engine 290, hosting 144, storage 81) |
| `System.cmd("git"` в lib | 180 вызовов; ~62 приватных `defp git/…` с 6 разными формами возврата |
| `@callback` | 464 в 89 файлах (большинство — легитимные extension-порты) |
| чтения env вне Config-модулей | ~58 мест в 15 пакетах |
| крупнейшие модули | `loop/runner.ex` 3582, `gatehouse/tests/lanes.ex` 2457, `loop/watch.ex` 2064, `lagrange_app/probe.ex` 1956, `mix/tasks/lagrange.loop.ex` 1937, `gatehouse/gates.ex` 1802, `engine/flow/runner.ex` 1469 |

Оценка сокращаемого объёма: **~25–35k строк (8–10% lib)**:
- ~12–18k — нарратив (комментарии, ⚠️, раздутые moduledoc), который сами конвенции запрещают;
- ~5–7k — истёкшие upgrade-шаги и compat-код (`lagrange_platform`, Axonn-шимы, `lagrange.install`);
- ~6–9k — структурная дедупликация.

---

## 1. Баги и дыры (чинить первыми, каждому — падающий тест до фикса)

### 1.1 Деньги
1. ✅ **Подтверждение и возврат кредит-пака идут не через того провайдера, которым платили.** `lagrange_billing/.../credit_packs.ex:141` — `Payments.confirm(ref, orders())` без `provider:`, и `Payments.configured/1` (`payments.ex:194`) берёт провайдера по умолчанию. То же у `effects/refund_credit_payment.ex:11` и `subscriptions.ex:945`. Если провайдеров больше одного: оплаченный пак не начисляется (AmeriaBank не шлёт уведомлений), а возврат падает на всех 8 попытках. Фикс: передавать `provider:` (~6 строк).
2. ✅ **Stripe-возврат за продление всегда падает.** `lagrange_payments/stripe.ex:124` `refund/3` всегда вызывает `retrieve_session`, а реф продления — это `pi_…` (PaymentIntent). При этом `providers/stripe.ex:80` в `payment/1` префикс `pi_` обрабатывает. Фикс: ветка по префиксу.
3. **Овередж и принудительное списание при продлении считаются по календарному месяцу, а не по периоду подписки** (вывод по коду). `subscriptions.ex:618-640` → `PeriodStanding.of` → `billing.ex:202-216`: в момент продления условие `current_period_end > now` ложно, и срабатывает фолбэк. `CreditPacks.drawn` при этом читает ключ периода подписки. Риск двойного списания.
4. **AmeriaBank:** `ameriabank.ex:151` применяет правило «только целые драмы» ко всем валютам, так что USD 10.50 отклоняется. Экспонента захардкожена как `"AMD"`. Повторный частичный возврат даёт `{:refunded_elsewhere,_}`, потому что billing не передаёт `:refunded`.
5. **Цена проходит через float**: `model_access/api.ex:381,429` → `consumption.ex:264`.
6. **Мягкий лимит AI-шлюза**: `hosting/ai_gateway.ex:179-187` сначала читает остаток, потом вызывает модель, без атомарной резервации. В тот же модуль встроено своё меню моделей и свой путь метеринга (без USD-строки `:requests`, cache-токены теряются).

### 1.2 Гейты (ложно-зелёный precommit)
7. ✅ **Повтор Mix-шага после build race проходит, не запустившись.** `gatehouse/steps.ex:448` использует `Mix.Task.run`, а повторный вызов в той же VM возвращает `:noop`. `gates.ex:575` отображает `_ -> {:ok, nil}`, поэтому `compile` после гонки «проходит». Тот же catch-all пропускает `:error` и `false`. Фикс: `Mix.Task.rerun` и не-ok исход для `:noop/:error/false` (~5 строк).
8. ✅ **`tasks.md` разбирается шестью способами, и разборы расходятся.** `archive_ready.ex:85` считает открытыми только `" "`, поэтому `[~]` невидим и change выглядит готовым к архиву; `task_ledger` теряет такую задачу. Фикс: все места через `Tasks.line/1`. *Уже покрыто утверждённым `read-every-task-line-through-one-parser`.*
9. **Два реестра OpenSpec-проверок разошлись.** В `ops/lib/gates.ex:274-455` нет ChangeFolder, Store.Journals, Freeze, InferredDependencies и DesignBytes, а `preset_coverage_test` этого не ловит. Продуктовый `mix gatehouse.openspec.check` работает без кэша и последовательно.
10. **«Изменённые пути» вычисляются пятью способами**; `risk.ex:80` и `quarantine.ex:300` захардкодили `origin/main` вместо `Base.ref`.
11. **ProjectKey** отбирает файлы dev-зависимостей регэкспом `defmodule` и не видит `alias Foo.{Bar}`/`use`, поэтому возможен устаревший «cached» (вывод).

### 1.3 Надёжность и процессы
12. ✅ **`Agent.Cli.collect` (`loop/agent/cli.ex:248`)** ждёт в `receive` без `after`: зависший CLI блокирует цикл навсегда. `stop/1` шлёт TERM только прямому ребёнку (под `:as` это `sudo`). `Task.shutdown(:brutal_kill)` поверх `System.cmd` (`after_landing.ex`, `steward.ex`, `hosting/beam/remote.ex`) оставляет живой ОС-процесс. Внешние команды без таймаута: `pg_dump/psql/pg_restore`, `docker`, `cp`, продуктовые shell-хуки. Готовый паттерн уже есть: `loop/preformat.ex:113` (Port + дедлайн + KILL) и vendored MuonTrap.
13. ✅ **Утечка Postgres-соединений в hosting**: `data_store/connection.ex:106-140` создаёт процесс через `spawn` без link и хранит его в process dictionary. Если вызывающий упал до `close/1`, владелец и бэкенд БД остаются навсегда. Плюс фиксированный `sleep 250ms` на каждое подключение. В kernel уже есть правильный `with_conn` (`platform_release_database.ex:247`). Минимальный фикс: владелец мониторит вызывающего и закрывается по `:DOWN`.
14. ✅ **Потеря песочниц при падении шлюза**: `release_on_loss.ex:15` в `after_transaction` делает `{:ok, _job} = RestartSandbox.restart(...)` в цикле. Если одна вставка упала, остальные песочницы остаются без placement и без рестарта. Фикс: release и вставки в `after_action`, в той же транзакции.
15. ~~**Гонка вебхука Stripe**~~ *Снято при проверке:* `register_payment_webhook.ex:12` не включает `:executing` намеренно. Триггер во время прогона должен поставить свежий прогон («bring up to date»), иначе изменение ключа во время прогона потеряется.
16. ✅ **Дедупликация flow-джобов фактически выключена**: `engine/flow/runner.ex:87` пишет `"generation" => Ash.UUID.generate()`, а уникальность включает generation. Шаги `{:action,…}` выполняют побочный эффект до того, как появляется строка стадии (вывод). *Отложено: этот код перепишет `run-a-flow-through-one-deep-interface`.*
17. **Повтор неидемпотентной команды** в `hosting/interface.ex:520-545`: после «ремонта» та же команда (`ecto.migrate`) запускается снова.
18. **Неатомарные записи состояния**: `loop/hosts.ex:121` (read-modify-write без лока). Фиксированный `.tmp` в `verdict_react.ex:302`, `observability/agent.ex:381`, `warm.ex:228`. `System.pid()` как суффикс temp-файла одинаков для всех писателей в одной VM.
19. **Пять реализаций pid-lock** с разными правилами протухания. Только две проверяют время старта процесса, остальные полагаются на `kill -0`, поэтому переиспользованный pid держит чужой лок. `Gc.alive?` и `Watch.alive?` расходятся.
20. **Git без `GIT_TERMINAL_PROMPT=0`/`BatchMode`** почти везде (3 из 20 сетевых мест): push/fetch в автономном прогоне могут повиснуть на промпте. В лупе ssh без `ServerAliveInterval`.

### 1.4 Безопасность и изоляция
21. ~~**CSP по умолчанию только report-only**~~ *Снято: report-only по умолчанию задуман (SCR-002, решение D7 в `send-a-content-security-policy-from-the-shell`).* Остаётся дублирование: Политик две (`web_kit/csp.ex`, `plugs/content_security_policy.ex`) плюс своя в admin.
22. **Сегменты ключей хранилища не требуют UUID** (`storage/objects.ex:940`, `filesystem.ex:325`, копии друг друга). Тенант `"exports"` или `"platform"` пересекается с системными префиксами, и `delete_prefix("exports")` снёс бы экспорты всех. Run с именем `"workspaces"` указывает на родителя всех workspace'ов. Сейчас передаются UUID (вывод), но защиты нет.
23. **RLS-тенант кладётся в process dictionary в `change/3`, а не в `before_action`** (`resource/changes/set_tenant_setting.ex:13` и копия в kernel `set_row_tenant.ex`). Два changeset'а одного ресурса, собранные до выполнения, перезапишут тенанта (правдоподобно, не воспроизведено).
24. ~~`Signature.key/1` и `binary_to_term` без `:safe`~~ *Снято при проверке:* секреты endpoint'ов генерирует сама платформа (`Signature.generate/0`), а `verify/4` используется только в тестах. `:safe` в кэшах gatehouse сломал бы чтение кэша с новыми атомами, а кэши локальные и пишутся самим gatehouse.
25. JS-хуки китов импортируют файлы, которых кит не поставляет: `@/js/passkey/get.js`, `@/js/core/flash_timeout.js`, `@/js/studio/draft/draft_hook.js`. Это скрытый контракт с продуктом.

Проверено и в порядке: SSRF-guard один (`Lagrange.Http.Destination`) и сделан хорошо (редиректы, v4-mapped, NAT64, порты, лимит тела); Stripe HMAC + `secure_compare`; идемпотентные гранты; деньги в целых минорных единицах; `raw/1` в админке безопасен; `String.to_atom` на внешнем вводе нет.

---

## 2. Дублирование и перекрытия (сквозные темы)

| # | Что | Где | Предложение | ~строк |
|---|---|---|---|---|
| D1 | **Git-шеллинг** | ~62 `defp git` в gatehouse (30), gatehouse_openspec (19), ops (6), loop, gen, engine, storage; 15 копий `--git-common-dir`; 7 парсеров `worktree list --porcelain`; 2 копии snapshot-tree (`loop/worktree.ex:270` ≈ `gates.ex:1500`) | Перенести `Lagrange.Loop.Git` вниз как `Gatehouse.Git`: `run/3 → {:ok,out}\|{:error,out}`, `Executable`, таймаут и prompt-off env по умолчанию, `lines/2`, мемоизированный `common_dir/1`, `worktrees/1`, `snapshot_tree/1` | 400–500 |
| D2 | **Лендинг ×4** | `loop/land.ex` (копия `Land.Steps` без проверки «merge tree == graded tree»), `Gatehouse.OpenSpec.Land`, `ops/land.ex`, `ops/land_batch.ex` (`rehearse/rev/merge/git` скопированы) | Один `Land.Steps`, остальные адаптеры | 170+ |
| D3 | **Мелкие ОС-примитивы** | 5 pid-lock'ов, 9 проверок «процесс жив», 17 атомарных записей, 6 shell-quote для ssh, 3 ssh-option наборов | `Gatehouse.PidLock` (pid+lstart), `Gatehouse.AtomicFile.write!`, `Gatehouse.Ssh`, один `Cmd.run(argv, timeout:)` поверх MuonTrap | 200 |
| D4 | **HTTP-ядро ×2, Stripe-клиент ×2** | `payments/http.ex` ≈ `kernel/http.ex` (тот же `@cap`, `bounded/3`); `billing/providers/stripe/request.ex` — второй Stripe-клиент с другой формой ошибки | Ядро bounded-request в `lagrange_resource`; billing ходит в `LagrangePayments.Stripe` | 110–150 |
| D5 | **Ожидание ёмкости ×4** | `publish/phases.ex:383` (sleep до 30 мин внутри job!), `:487`, `placements.ex:716`, `workers/await_capacity.ex` (единственный, кто снузит) | Везде `{:snooze, …}` | 150 |
| D6 | **Две stage-runtime в engine** | `flow/runner.ex` повторяет `StageWorker.ensure_running/fetch/fail/start`; разная политика `fail_run` (`{:ok,_} =` против `_ =`) | Общий `Run.Admission` | 150–250 |
| D7 | **Два рендерера плана в gen (уже разошлись)** | `gen.plan` через argv-задачи и `Plan.render` через `Resources`: разная семантика `:for_visitor`, два repo-модуля; два интерпретатора формата правок | Igniter-задачи как тонкие писатели `Plan.render` | 600–1000 |
| D8 | **Аутентификация customer/operator** | `accounts/{token,passkey,passkey_challenge}.ex` ≈ `operators/*` (отличия в основном в именах), 2 expiry-воркера; проверка passkey-assertion дважды (`operators.ex:167` vs `verify_passkey.ex:76`) с разной реакцией на регрессию счётчика; 2 копии `PasskeysLive`, хук `.PasskeyCreate` ×3 | `Spark.Dsl.Fragment` на вид ресурса, один `Passkeys.assert/…`, один passkeys-компонент в web_kit с backend-модулем | 500–700 |
| D9 | **Конфиг и время ×3** | `Lagrange.Config` / `LagrangeApp.Config` / `LagrangePayments.Config`; `Engine.Clock` / `LagrangeApp.Clock` / `LagrangePayments.Clock`, при этом kernel (45), hosting (51) и billing (15) зовут `DateTime.utc_now()` напрямую, и замороженное время тест-кита до них не доходит | `Lagrange.Clock` в resource рядом с `Lagrange.Config` | мало строк, выигрыш в корректности |
| D10 | **Два реестра расширений** | `Lagrange.Extension`-колбэки и app-env `gathered/1` (`:ash_domains`, `:tenant_lifecycle`, …) с двумя фильтрами «зарегистрирован»; «вызови опциональный колбэк, если экспортирован» написано 3× в kernel и ~41× `function_exported?` в engine | Один реестр — колбэки расширения; `use`-behaviour с дефолтами вместо `Pipelines.call(seam, :atom, …)` | 220–270 |
| D11 | **Метеринг ×4** | raw Ecto по строковой таблице `"consumption_records"` (`metering.ex:75,127`), `Ash.sum`, `Ash.aggregate`, `PeriodSums`; три вычисления «потрачено за период» (PeriodStanding, overage, gateway) | Один модуль запросов; `project_tokens` через `PeriodSums` | 100 |
| D12 | **Мелочь** | sha256-hex inline ~10× при наличии `Lagrange.Checksum.sha256` (и дубль `Engine.Digest.bytes`); 7 `slug/1`, 6 `seconds/1`, 3 duration; Decimal-коэрсия 5× с разной политикой nil; fetch-or-tag ×9 в engine; SSE-парсер ×2 (`lagrange_ai` vs `anthropic.ex`); HTML-link scraper ×2 и redirect-loop ×3 в hosting; сегмент-валидатор ×2 в storage | Переиспользовать существующие хелперы | 200 |
| D13 | **Тест-поддержка** | 4 polling-хелпера (`Within.until`, 3 `eventually.ex`), 2 TestPolicy (browser/site), 3 tenant-isolation кита, 116 inline shell-стабов в host-тестах (`lagrange-as` в 17 файлах) | Всё в `lagrange_test_kit`; общий stub-map в `LoopHostCase` | 800+ (тесты) |
| D14 | **Админ-UI** | 25 вызовов `Layouts.admin` с 7 одинаковыми атрибутами; формы вручную при наличии `ash_phoenix`; 2 keyset-пагинации; 3 механизма idle-сессии; перевод ошибок скопирован 5×, причём `Shell.UI` вообще не ходит в gettext | Дефолты атрибутов / `<.admin_page>`; `AshPhoenix.Form`; один `Pager` на Ash `page:` + streams; один таймер + PubSub-revocation | 500–700 |

---

## 3. Хрупкие абстракции

- **Строковая и атомовая диспетчеризация.** `Pipelines.call(seam, :fun, args, default)`: 29 мест, опечатка тихо возвращает default. 41 проба `function_exported?`. Вид платежа закодирован префиксами ключей (`sub-`, `paynow-`, `credit-`, `refund-`, `convert-`), и `renew.ex` фильтрует через `string_starts_with`. Возможности провайдера выясняются через `function_exported?`/`module_info`. Id провайдера моделей живёт в 4 реестрах (`Tier` не знает `:openai_compatible`). `resume_refused?` проверяет `inspect(reason) =~ "No conversation found"`.
- **Обход проверки слоёв.** Upgrader в kernel несёт переименования верхних слоёв (303 строки `Lagrange.Engine.*`/`LagrangeWeb.Shell.*`) и пишет `Module.concat(["Lagrange.Engine"])`, чтобы layer-check их не видел. Шаги нужно перенести в `lagrange_engine.upgrade`/`lagrange_web_kit.upgrade`.
- **Текстовые правки кода.** gen вставляет роуты после литерала `"    pipe_through :browser\n"`, регэкспами внедряет `:if={Roles.allowed?…}` в только что сгенерированный HEEx и регэкспами удаляет seed-блоки. Elixir-декларации разбираются регэкспом по отступам (`scenario_links.ex`, ещё 5 экстракторов `defmodule`), хотя `Graph.References` уже работает через AST.
- **Shell-как-строка.** `materialized_app.ex:351` собирает Elixir-лаунчер heredoc'ом, склеивает строки через `"; "` и прячет его в `sh -c '…'`. Лучше `LagrangeApp.Serve.main/0`.
- **Process dictionary как канал передачи.** 17 `Process.put/get` в `lagrange.loop`. Кэши `remote_seats` в `heavy_run/queue.ex` игнорируют свои аргументы. Глобальный `Application.put_env` для `prompt_override` в replay создаёт гонку между параллельными прогонами. Hosting пишет `put_env(:ex_sandbox, …)` при загрузке.
- **Тестовые хуки на продакшен-путях.** `Recording.take_failure` выполняется на каждый put. «Public so tests» встречается 22× в hosting. 6 ре-экспортов для тестов в `DeploymentWorker`.
- **Порты-форвардеры.** `Port.Workspace` — 41 колбэк (git, проект, сеть, sandbox, holder в одном). ~120 ручных `Binding.call`-форвардеров. Трёхшаговая цепочка делегатов в hosting: `PlatformPort` → `Lagrange.Hosting` (30 `defdelegate`) → `Interface` → `Reconcile/Lifecycle`.
- **Формы возврата.** `Events.transact` возвращает `{:ok, {:ok, x}}`, и ~12 вызывающих разворачивают это вручную. 6 форм у `git/2`. `{:error, atom}` / строка / кортеж / Splode-struct смешаны на границах пакетов; `Attach.Refused` — единственный `Refused` не на Splode.

---

## 4. Производительность

1. **Engine StageWorker**: `existing_stage` ✅ читает все стадии рана и фильтрует в Elixir до 3× за джоб, хотя identity `one_attempt_per_role` позволяет прямой `get_by`. `queued?/2` фильтрует `oban_jobs` по `args->>'run_id'`, а `args @>` мог бы использовать GIN.
2. **Горячие чтения**: тиры и plan cap читаются на каждое разрешение профиля (версионированные, с коррелированным `not exists`), хотя меняются редко; нужен persistent_term с инвалидацией на `:publish`. `PeriodStanding.of` (~6 запросов) выполняется 4× за ран (`engine/budget.ex`). `project_tokens` сканирует месяц на каждый запрос AI-шлюза.
3. **Observability**: в fold нет `SKIP LOCKED`, read-then-upsert идёт построчно, на час перечитывается 60 минутных строк. `RollupReporter` пишет по одной строке, группирует funnel-события в Elixir, делает `:persistent_term.put` на каждый flush (глобальный GC) и сдвигает курсор до записи (теряет счёт при ошибке). Нужны `bulk_create`, `GROUP BY` в SQL и `ON CONFLICT … count = count + EXCLUDED.count`.
4. **Публикация держит слот очереди до 30 минут** (`publish/phases.ex:383`, sleep внутри job), см. D5.
5. **Неограниченные выборки**: `list_runs_with_expired_capture` без лимита и без отметки swept, то есть растёт вечно. Истории в 6 админ-экранах без limit. `agent_matrix` строит колонки × субъекты в mount.
6. **Двойной mount**: ~11 LiveView без `connected?`/`assign_async`; `agent_profile_live` дважды выполняет `Atlas.build`. Операторская сессия перечитывает токен и оператора на каждое событие плюс два таймера.
7. **Gatehouse**: `tree_hash` (копия индекса + `add -A` + `write-tree`) выполняется 3–4× за precommit. `Gates.changed/0` не кэширован и вызывается на каждый scoped-шаг и каждый `idle?`. `passed_earlier` спавнит `git diff` на каждую строку ledger'а. `Gatehouse.Config.read` делает `Code.eval_file` на каждый вызов, а луп зовёт `Config.load` в 21 месте. Только 4 из 166 git-вызовов идут через `Executable`. `Land.turn` поллит раз в секунду без дедлайна.
8. **Память**: `browser/render/resources.ex:378` держит все ресурсы (до 300 МБ) и только потом применяет лимит 40 МБ; `Objects.get` буферизует тело целиком до проверки размера.

---

## 5. Сопровождаемость

- **Нарратив против собственного правила.** ~45k строк doc и ~9.5k комментариев, 570 `⚠️`, 259 moduledoc длиннее 20 строк. Хуже всего storage (соотношение doc к коду 0.54), site (0.43), hosting (0.39). Ash `description` повторяет соседние комментарии. Это самый дешёвый и самый большой рычаг сокращения: убрать «почему» в OpenSpec change, оставить по одному ⚠️ на блок. Проверку `check_comments` стоит ужесточить, а не только чистить вручную.
- **Гигантские модули.** `loop/runner.ex` (3582 строки, 236 функций), `lagrange.loop.ex` (57 подкоманд, диспетчер по строке, каталог команд задан дважды: в moduledoc и в `Mcp.@tools`), `gates.ex` (планировщик + IO-сервер + ledger + ключи + отчёты), `tests/lanes.ex` (`run_lanes` на 304 строки, Agent'ы останавливаются вне `after`), `LagrangeApp.Probe` (161 defp), `agent_profile_live` (1021). Нужна одна таблица команд, из которой выводятся help, MCP-tools и switches; `Gates` стоит разрезать на `Scheduler`/`Ledger`/`Report`.
- **Мёртвая поверхность.** В engine 33 из 182 `define(` без вызовов (выборочно проверено 9 из 9, но возможен AshOban/JSON:API/внешний продукт). В gatehouse 14 функций без вызовов, ~80 только из тестов, ~29 можно сделать `defp`. `Payments.charge/4` мёртв, причём продления обходят его проверку `recurring?`. Сюда же `Steps.bind/2`, `DeploymentWorker.switch_over/2`, `Platform.Config.jobs/0`, `Objects.template_key/3`, `Swimlanes`, неиспользуемые `show/hide`/`list/1`/`tone_text`. Зависимость `live_optimistic` в web_kit используется только в комментарии. У `lagrange_canvas` нет потребителя в репозитории.
- **Истёкший compat-долг.** 14 upgrade-шагов к коммитам 10-29…11-21 (~5k строк в kernel). `lagrange_platform` с `platform_fallback` на каждом чтении `:lagrange_kernel` env. Axonn-шимы в test_kit/web_kit/hosting (каждый DB-секрет пишется дважды; `secret_key_base` привязан к строке `"axonn secret_key_base"`). `lagrange.install` («удалить после 2026-12-31»), путь AxonnKit 0.1→1.0. `:tenant_content_domains` читается, хотя upgrader его удаляет.
- **Дрейф mix.exs.** jason `~> 1.2` в 11 пакетах и `~> 1.4` в 5, ecto_sql 3.12/3.13, plug 1.15/1.16 и т.д.; пути зависимостей записаны двумя способами. Общий хелпер невозможен из-за hex-публикации, поэтому нужен гейт-шаг согласованности ограничений. Два JSON-движка (stdlib `JSON` в tooling, `Jason` в runtime), смешаны в одном gatehouse.
- **Правило «env только в Config» не соблюдается** в ~58 местах. Похоже, `package_surface` их не ловит: стоит расширить проверку, иначе правило так и останется `(unenforced)` по факту. В engine есть `Config.of/1` без вызовов из lib, а `Config.oban/0` игнорируется в 8 местах с голым `Oban` (у хоста с `oban:` очереди тихо разойдутся).

---

## 6. Что добавить к списку направлений

К «дубли / оверлепы / дыры / хрупкие абстракции / сокращение / стандартизация / паттерны / производительность / поддерживаемость» стоит добавить:

1. **Денежная корректность как отдельная ось**: провайдер-привязка операций, период расчёта, валютные экспоненты, Decimal без float. Здесь нашлись самые дорогие баги.
2. **Честность гейтов**: может ли гейт сказать «зелёно», ничего не проверив (`:noop`, `{:ok,nil}`-catch-all, расхождение реестров, кэш на неполных входах).
3. **Жизненный цикл ОС-процессов**: таймауты, убийство дерева процессов, linked-владельцы, отсутствие sleep внутри джобов.
4. **Идемпотентность и уникальность джобов**: unique-состояния, детерминированные generation, `insert_all` в транзакции, повтор только для идемпотентных команд.
5. **Швы тестируемости** (Config/Clock/Executable): одна точка, через которую тест подменяет мир. Сейчас швов три, а часть кода их обходит.
6. **Срок жизни compat-кода**: дата истечения у каждого шима и гейт, который валит истёкший.
7. **Исполняемость правил**: каждое `(unenforced)`-правило CLAUDE.md, которое нарушается десятки раз (env вне Config, нарратив), — кандидат в проверку.
8. **Единые формы ошибок на границах пакетов**: Splode `%Refused{reason}`.
9. **Сквозные инварианты состояний**: `Run.terminal_states/live_states/ended?` вместо 9 inline-списков; guard'ы, выведенные из state_machine.

---

## 7. Предлагаемый порядок (OpenSpec-changes)

**Волна 0: баги, каждый с падающим тестом. Черновики написаны (`status: draft`):**
- `charge-and-refund-through-the-paying-provider`: `provider:` в confirm/refund/credit, Stripe `pi_`-refund, AmeriaBank AMD-only. Помечено `critical`, утверждает только человек. Decimal вместо float вынесен в Non-Goals как отдельный замер.
- `fail-a-gate-step-that-ran-nothing`: `Mix.Task.rerun`, `:noop` как провал, `Base.ref` в risk/quarantine.
- `fix-two-runtime-gaps-found-on-1127`: ReleaseOnLoss в транзакции, владелец соединения мониторит вызывающего.
- `bound-a-silent-agent-cli-turn`: `loop: [silent_minutes:]` (30 по умолчанию) в `Agent.Cli.collect`.
- Уже покрыто активными изменениями: разбор `tasks.md` (`read-every-task-line-through-one-parser`), поиск провайдера (`find-a-billing-provider-through-one-function`), flow-дедупликация (`run-a-flow-through-one-deep-interface`).
- Перенесено в волну 1: уникальные temp-имена (`AtomicFile`), `GIT_TERMINAL_PROMPT=0` (`Gatehouse.Git`), `:openspec_check` в preset_coverage (нужен ответ владельца).

**Волна 1: общие примитивы внизу (наибольший выигрыш дедупликации)**
- `Gatehouse.Git`, `Gatehouse.Cmd` (таймаут + kill дерева), `AtomicFile`, `PidLock`, `Ssh`; затем миграция ~60 копий
- `Lagrange.Clock` и bounded-HTTP в resource; один Stripe-клиент
- единый `Land.Steps` (loop + ops поверх gatehouse_openspec)

**Волна 2: структурная консолидация по пакетам**
- engine: `Run.Admission`, `transact` с плоским возвратом, identity-read стадии, `use Port` с генерацией форвардеров, behaviour-дефолты вместо `Pipelines.call`, общие changes в lifecycle
- kernel: Dsl.Fragment для auth-ресурсов, один `Passkeys.assert`, один реестр расширений, перенос upgrade-шагов верхних слоёв
- gen: Igniter-задачи поверх `Plan.render`, Igniter router helpers вместо сплайсов
- admin/web: общий passkeys-компонент, `AshPhoenix.Form`, `Pager`, `<.admin_page>`, `assign_async`
- hosting: snooze вместо sleep, один `SandboxHttp`, убрать трёхшаговые делегаты

**Волна 3: объём и производительность**
- чистка нарратива (≈12–18k строк) с ужесточением `check_comments`
- закрыть compat-окна: `expire-compat-packages-in-one-change`, floor-pin upgrade-шагов, Axonn-шимы
- observability SQL-rollup; кэш тиров и plan cap; `PeriodStanding` один раз за ран; кэш `tree_hash`/`changed` в gatehouse
- разрезать `loop/runner.ex`, `lagrange.loop.ex`, `gates.ex`

---

## 8. Что не проверено и риски

- Тесты и гейты не запускались; денежные эффекты 1.1.3–1.1.4 и гонки (fold, RLS, flow-джобы, кап шлюза) выведены из кода.
- Изоляция тенантов за ~545 вызовами `authorize?: false` (engine 249, hosting 296) опирается на RLS и не аудировалась.
- «Мёртвые» публичные функции могут вызываться внешним продуктом (Axonn) через hex: перед удалением нужна проверка потребителей.
- Не читались глубоко: `beam/placements.ex`, `provision.ex`, `heavy_run/*`, `package_surface.ex`, `interaction.ex`, `hook.js` из live_optimistic, Ansible/shell в `lagrange_host/priv`.
