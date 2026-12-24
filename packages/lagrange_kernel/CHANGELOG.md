# Changelog

## Unreleased

- `mix lagrange.codegen` orders the migrations it generates (columns, unique keys, foreign keys; no index twice), and `mix lagrange.migrations.check` names a composite foreign key that comes before its unique key and an index created twice (`platform/FR-330`).
- Payments and sign-in as connections: the platform declares the directions `:payments` and `:sign_in`, used by call (`platform/FR-362`). `Lagrange.Integrations.use(tenant_id, direction, fun, opts)` finds the organization's default active connection (or `connection:`), reveals its credentials into a `Lagrange.Integrations.Context` and calls `fun.(adapter, context)`, each request through the context logged masked; an `{:error, %Failure{}}` answer counts toward the pause. A direction declares `use: :call`; `deliver/2` is required only of a provider of a delivered direction, and `deliver/4` refuses a direction used by call. With `lagrange_payments` present, `Lagrange.Integrations.Providers.Payments.Stripe`, `.YooKassa`, `.Tochka` and `.AmeriaBank` are `:payments` adapters: the provider's credential fields are the connection's secrets, the check asks for an unknown payment, and `adapter.call(ctx, function, args)` runs a provider function with the connection's credentials, each request logged masked through `Lagrange.Integrations.Context.exchange/2`.
- `Lagrange.Integrations.missing(tenant_id, need)` answers the providers that would meet a need `%{direction:, features:, currency:}` when no active connection of the organization does, `[]` once one does (`platform/FR-363`); a provider states what it does with the optional `features/0` and `currencies/0`.
- `Lagrange.Integrations.Callback` is a plug the product adds after the one that assigns `tenant_id`: a provider's `POST /_integrations/:provider/:connection_id` reaches that connection of the request's organization (`conn.assigns.tenant_id`) and the adapter's optional `callback/3`, which verifies it and fetches the payment again with the connection's credentials; the payments adapters do it through `LagrangePayments.Notification.handle/3` and log the fetch as `:callback` (`platform/FR-364`). A connection of another organization or none answers 404, a paused one 503.
- With `start_paused`, `Lagrange.Platform.Drain` monitors its Oban instance and resumes its queues when the instance restarts paused while the drain neither holds nor drains, so a database outage no longer leaves every queue paused (`deployment/FR-2219`).
- A job the keeper renews while it runs is recorded finished again (`platform/FR-338`). The renewal is the job's `meta.renewed_at`, which the fair engine's rescue reads, instead of `attempted_at`, which Oban's ack must match; before, such a job stayed `executing` until the Lifeline discarded it or ran it again.
- Public replacements for internals products name: `Lagrange.Platform.verify/0` runs the boot checks and each extension's `boot/0` and returns the failures, `[]` when the release can boot, in place of `Lagrange.Platform.Application.verify!/0`; `Lagrange.Product.channels/2` lists the declared channels whose adapter is available, or all of them with `all: true`, in place of `Lagrange.Product.Info.channels/1`; `Lagrange.Platform.Release.template_files/0` lists the release template files in place of `Lagrange.Platform.Release.Template.files/0`. The three old functions are deprecated and still work; their modules become internal when the compat window ends.
- `Lagrange.Integrations.Providers.Smtp` sends an organization's mail through its own SMTP server on the `:mail` direction, with `relay`, `port`, `tls` (`:ssl` or `:starttls`), `username`, `from_address`, `from_name` and the password as a declared secret (`platform/FR-306`, `platform/FR-307`). The relay's addresses are checked by the new `Lagrange.Http.Destination.address/2` before connecting, and TLS always verifies the certificate against the relay name. Replies map through `Lagrange.Mailer.Smtp.verdict/1`, shared with `Lagrange.Mailer.Relay` (`platform/FR-308`). Each exchange is logged through `Lagrange.Integrations.Context.record/4` without the password in any AUTH form; `ExchangeLog.write/2` takes plain summary maps (`platform/FR-310`). `Lagrange.Integrations.Channels.Mail` is the `:email` notification channel over the default mail connection, falling back once to the platform mailer; `Notification.Channel` passes `tenant_id:` to every email adapter (`platform/FR-309`). `Directions.Mail` takes `to` as one address or a list.

- `Lagrange.Mailer.Relay` sends through the host's SMTP relay with a login over `Swoosh.Adapters.SMTP` (gen_smtp), from `LAGRANGE_MAIL_RELAY_HOST`, `_PORT`, `_USERNAME` and `_PASSWORD`. A 5xx reply is refused and not retried, a 4xx or connection failure is unreachable and retried, and no answer holds the password. A production boot with the relay and no password stops naming `LAGRANGE_MAIL_RELAY_PASSWORD` (`accounts/FR-085`).

- `Lagrange.Platform.InvariantReconciler` reconciles every declared invariant each night, once per active tenant, on the `:maintenance` queue (`platform/FR-219`). The `invariant_sink` boot check stops a product whose invariants can report and that configures no sink (`platform/FR-128`).
- A job whose node is lost runs again after ten minutes instead of two hours, on every queue (`platform/FR-338`). Each node renews the jobs its queues run each minute, for at most two hours a job, so a job still running is neither rescued nor discarded.

- Each extension's children run under a supervisor of their own (`platform/FR-339`). One that gives up is logged and started again after 1 s, doubling to 60 s, and the platform and the other extensions go on; one that cannot start at boot still stops the boot. A child is found under its extension's supervisor, no longer in `Supervisor.which_children(Lagrange.Platform)`. Processes the platform starts run under a heap bound, 2 GiB or `config :lagrange_kernel, Lagrange.Platform, max_heap_mb:`, `0` for none; a process over it is ended and logged. A tighter bound the VM already holds stays.

- `Lagrange.Accounts.Locale.from_accept_language/1` selects a supported language for both the web locale plug and the published site's waking screen.
- An organization's session journal: `Lagrange.Accounts.BoundSession` records the `client_address` and `user_agent` a session bound from, and `:live` shows them; `BoundSessions.bound/5` takes them, the user agent cut to 512 characters. A migration adds the two nullable columns (`accounts/FR-072`). `[:lagrange, :accounts, :binding, :established]` fires from `BoundSessions.bound/5` for a first binding and for the organization a switch enters, and it and `[:binding, :ended]` carry the bound session's row id as `session_id`, so a product's journal pairs each start with its end; `BoundSessions.left/4` drops a session's row and tells its end, and `Telemetry.binding_established/3` and `binding_ended/4` take the id (`accounts/FR-072`). A withdrawal ends the person's sessions in that organization with the reason `:membership_withdrawn`, keeping their token and other organizations (`accounts/FR-073`). `BoundSessions.end_refused/1` ends, in one call, every live session the product's authority now refuses, a held password change excepted, and `:live` leaves out idle sessions (`accounts/FR-074`).

- Outside providers: a product declares `integrations do provider :acme_sms, direction: :sms, adapter: MyApp.AcmeSms end`, and its own directions with `direction` (`platform/FR-289`, `platform/FR-295`). An organization's members keep connections through `Lagrange.Integrations`: created as drafts with encrypted credentials, activated after the provider's `check/1` passes, paused, resumed, archived, one default per direction (`platform/FR-290`, `platform/FR-291`). `Lagrange.Integrations.deliver/4` sends through the named connection or the default active one; a provider adapter implements `Lagrange.Integrations.Provider` over `Lagrange.Integrations.Context`, whose `request/3` logs each call masked (`platform/FR-292`). Failures in a row are counted atomically and a connection pauses at `config :lagrange_kernel, Lagrange.Integrations, failure_limit:` (5), or at once on refused credentials, telling members once with the platform subject `:integration_failing` (`platform/FR-293`). `Lagrange.Integrations.Channels.Sms` is the `:sms` notification channel over the default SMS connection, by email where there is none; `Directions.Sms.segments/1` counts an SMS's billed parts (`platform/FR-294`). Migrations add the `integration_connections` table. `Lagrange.Integrations.Providers.Stub` serves development and test; a production release neither lists nor uses a stub provider.

- A subject's `default:` takes a channel list, `default: [:in_app, :email]`, besides `true` (email) and `false` (`accounts/FR-092`). A person's answer decides its own channel and the default decides the others, read when notifying, so no preference rows are written and later members get it. A default channel the product does not declare fails its compilation (`accounts/FR-094`). `Lagrange.Product.Declaration.default_channels/1` reads it. A channel adapter may implement `available_for?/1`; a notification on a channel that answers `false` for the organization goes by email instead, reported as `[:lagrange, :notification, :fallback]` (`accounts/FR-093`). Boolean defaults read as before.

- An in-app inbox: a product declares `channel :in_app, adapter: Lagrange.Accounts.Notification.InApp` and each notification a person turned on for it is kept as one unread `Lagrange.Accounts.InboxEntry`, one per subject and case (`accounts/FR-087`). A person lists, counts and marks only their own entries in the bound organization (`accounts/FR-088`); each committed write sends the unread count on `InboxEntry.topic/2`, which a live view follows with `InboxEntry.subscribe/2` (`accounts/FR-089`). A sender implementing `Lagrange.Accounts.Notification.Sender` writes only `render/2`, and optionally `readers/3`, asked once per notification (`accounts/FR-090`); `Lagrange.Accounts.Notification.notify/5` renders it in each person's language on every channel they chose, and the effect target `Lagrange.Accounts.Notification.Notify` runs it after the action commits (`accounts/FR-091`). `Channel` adapters receive `case:`, `title:` and `text:` and may answer `address/1`. Read entries are pruned after `config :lagrange_kernel, Lagrange.Accounts, notification_inbox_retention_days:` (180). Migrations add the `inbox_entries` table and its `read_at` index. A sender with only `deliver/2` is unchanged.

- `Lagrange.Http.request/3` takes `log: %{tenant_id:, operation:, connection_id:, message_ref:, secrets:, keys:}` and then leaves one redacted exchange entry per call (`platform/FR-284`); members read them with `Lagrange.Integrations.exchanges_for_message/3` and `exchanges_for_connection/3`, and entries are pruned after `exchange_log_retention_days` (30). `Lagrange.Http.Redact.redact/2` masks named secrets in their plain, URL-encoded, Base64 and Basic forms and common sensitive keys and headers (`platform/FR-285`). A logged call's returned error and warning are masked the same way (`platform/FR-286`). A migration adds the `integration_exchanges` table.

- The `secret_key` boot check: a production boot stops when `LAGRANGE_SECRET_KEY` is unset or not 32 bytes of Base64, or `LAGRANGE_SECRET_PREVIOUS_KEY` is set and invalid, naming the variable; dev and test warn (`platform/FR-280`). Both are kernel config keys. Webhook endpoint signing secrets are declared secrets: `register` and `rotate_secret` return the new secret once as the result's `:secret` metadata, no longer as the attribute, and a migration seals the secrets of endpoints stored before the upgrade (`webhooks/FR-007`).

- Oban job meta carries the test owner as `lagrange_owner`, and the platform drain broadcasts and listens on `lagrange:drain`; both still read the old `axonn_owner` and `axonn:drain` until 2026-12-31 (`platform/FR-274`). The kernel's test repo defaults its database to `lagrange_kernel_test`.

- A product declares the languages it speaks besides English: `locales do locale :zh, name: "中文", english: "Chinese" end` (`platform/FR-035`). `Lagrange.Accounts.Locale` is `[:en | declared]` at run time, its `label/1` is the declared `name`, and a stored language the product no longer declares reads as English and is logged once (`accounts/FR-010`). The kernel's `language` Gettext domain is gone. The upgrade writes the section into a product whose `priv/gettext` has a `ru` or `zh` directory, each language's own name read from the kernel's `locales` catalogue, and names any other language it finds for the product to declare itself.
### Breaking

- Email-domain joining is gone: `Lagrange.Accounts.EmailDomainClaim` (`join_label/0`, `join_name/1`) and the `Lagrange.Platform.TestSupport.Generators.Accounts.domain_offer/0` generator. A migration drops the `email_domain_claims` and `join_exclusions` tables. The upgrade names each call of `Lagrange.Accounts.DomainJoining.offers_for/1` and `join/2` a product still makes.

- `Lagrange.Platform.Release.Template.build/3` and `Lagrange.Platform.Suite.prepare/2` take `roles: [owner: o, app: a]`: the template build connects, migrates and owns as the owner (`testing/FR-1182`).
- `Lagrange.Product.Runtime.config/2` keeps a variable its row parses to `false`, so an off switch such as `LAGRANGE_CADDY_RECONCILER=0` overrides a `true` in `config/*.exs`; it dropped the value (`platform/FR-087`). Rows that read one required variable are satisfied when any of them takes its value, and a missing variable is named once.
- The upgrade moves a product's `Lagrange.Engine.Run.Request.Refused` to `Lagrange.Engine.Port.AgentRuns.Refused`, and a match on its `reason`, in a struct pattern or in a function head of a `defimpl` for it, to `detail`, with one notice per site (`engine/FR-574`).
- The upgrade moves a product's `Lagrange.Engine.Flow.Runner.start/3`, `Lagrange.Engine.Workers.StageWorker.enqueue/2,3,4` and `Lagrange.Engine.Admission` `claim/2`, `occupy/2` and `open/2` calls to `Lagrange.Engine.Flow.start/3` and `Lagrange.Engine.Port.AgentRuns`, a bare `StageWorker` or `Flow.Runner` to `AgentRuns.stage_worker/0` or `Flow.worker/0`, and drops the alias once nothing names the module (`engine/FR-574`). It names each reference it leaves, such as `Admission.release/1`, with one notice per line.
- The upgrade moves a product's `Lagrange.Engine.signal/4` calls to `Lagrange.Engine.Flow.signal/4`, and its `Lagrange.Engine.stage_product/2`, `load_stage_products/1`, `stage_products_of/2`, `run_environment_id/1` and `now/0` calls to `StageProducts`, `RunWorkspace` and `Clock`, piped calls included, with one notice per call (`engine/FR-574`).
- `mix lagrange_kernel.upgrade` prints one notice per call it moves from `Lagrange.Engine.signal/4` to `Lagrange.Engine.Port.AgentRuns.signal/4`, naming the file, the line and the new `{:error, %Refused{reason: :run_finished}}` answer (`platform/FR-141`).
- `Lagrange.Outbox.recorded?/3` answers for one tenant: a key recorded in another tenant is not recorded, and an effect the outbox holds per tenant, asked about without one, raises naming it (`platform/FR-140`). `recorded?/2` asks about a platform effect. The upgrade prints a notice naming each file and line that calls `recorded?/2`, and each product module that implements the `Lagrange.Resource.Effects.Outbox.recorded?/2` callback.
- The upgrade moves a product's `Lagrange.Engine.signal/4` calls to `Lagrange.Engine.Port.AgentRuns.signal/4`, touching only the files that make one (`engine/FR-547`). A signal to a run already over now answers `{:error, %Refused{reason: :run_finished}}` where it answered `:ok`.
- The `lagrange_fonts` package is gone. `lagrange_platform` holds no code or tests and only depends on the four packages below; it goes once no product names it. The upgrade replaces a product's `lagrange_platform` dependency with `lagrange_kernel`, `lagrange_billing`, `lagrange_storage` and `lagrange_resource`, each it does not list yet, in the line's own options and path style (`platform/FR-125`). A product that bumps its pin by hand makes that edit itself.
- `ash_authentication` is 4.15.1, closing EEF-CVE-2026-110826: a password change through `change_password`, or any other non-atomic update, now ends every session the account held, the caller's among them (`accounts/FR-026`). A reset already did.
- The upgrade defines `fetch_locked/1` in the product's `mix.exs` and starts the `test`, `precommit` and `prepush` aliases with it, adding a `test` alias when there is none (`testing/FR-1009`). A fresh checkout's first run then fetches what `mix.lock` names and the deps directory lacks.
- The upgrade adds `{:"restated deps", LagrangeGen.RestatedDeps.Check}` to the product's `precommit` gate (`platform/FR-105`). It fails on a dependency the product's `mix.exs` pins that a Lagrange package declares: delete the line, and add the app to `extra_applications` if the product calls it.
- `mix lagrange.upgrade` appends `{:"encapsulated libraries", LagrangeGen.Encapsulated.Check}` to the product's `precommit` gate through `Lagrange.Product.Upgrade.gate_encapsulated/1` (`platform/FR-132`). A reference to `ExSandbox` or `AshSandbox` it then reports moves to the `Lagrange.Hosting` call `UPGRADING.md` maps it to.
- `mix lagrange.host.playbook` writes the `provisioner_role` of the `names` section as `lagrange_provisioner_role` (`deployment/FR-199`). Declare the name, regenerate, and remove any `lagrange_provisioner_role` host variable.
- `Lagrange.Product.Runtime` treats a blank value as unset (`platform/FR-087`). `Lagrange.Product.Wiring` and the `test` alias upgrader accept an alias written as a local function that hands a literal `--no-start` to `Mix.Task.run` or `Mix.Task.rerun` (`testing/FR-920`). The upgrader no longer moves `payments` out of `identity`: such a definition does not compile (`platform/FR-102`).
- `mix lagrange.doctor` fails `named_modules` on a framework name in the product's shipped source that no compiled framework code knows, such as a child the pin removed (`platform/FR-073`).
- `mix lagrange.doctor` and `doctor!/0` adopt the defaults the boot adopts first, so a product that sets no key of a default passes as it boots (`platform/FR-068`).
- `Lagrange.Platform` takes `:domains`, the domains whose triggers the job queue schedules, and the upgrade carries a former `children/3` domains argument onto it (`platform/FR-086`).
- A product supervises `{Lagrange.Platform, product: MyApp.Product}`, the one child that runs the boot checks and starts the tree (`platform/FR-086`). `Lagrange.Platform.Application.boot!/0`, `children/3`, `oban_config/2` and the `:start_platform?` key are gone; `Lagrange.Platform.oban_config/2` takes the last one's place.
- `Lagrange.Product.Runtime.config/2` reads the environment under the names `Lagrange.Product.Names.table/1` holds (`platform/FR-087`).
- `identity` loses `payments`, which moves to `billing`; `engine` holds `pipelines` and `event_sinks`, `tenancy` holds `participants` (`platform/FR-102`). `product_name` and `Lagrange.Extension.tenant_content/0` are gone, so no fact holds two names.
- `mix lagrange_kernel.upgrade` runs `Lagrange.Product.Upgrade.Connection`: it moves those facts to the definition, removes each key equal to a default, rewrites the `Application`, the test helper, the `test` alias and `runtime.exs`, and names what it cannot rewrite with the replacement (`platform/FR-079`). See `UPGRADING.md`.
- `Lagrange.Platform.Suite.prepare/2` writes a product suite's config, and a call without `migrations:` has no `build`. The repo takes `LAGRANGE_DB_PORT` beside `LAGRANGE_DB_HOST`, `MIX_TEST_PARTITION` in its database name, and the pool `testing/FR-060` derives.
- `Lagrange.Product.Wiring.findings/1` names each place a product departs from
  the standard shape, and a `departures` section on the definition records the
  ones it keeps and why (`platform/FR-093`).
- The Axonn name leaves what people see (`platform/FR-083`, `packages/lagrange_kernel/UPGRADING.md`): `Lagrange.Config.product_slug/0` names the join and challenge DNS labels and the passkey cookie, and `LAGRANGE_DB_SUPERUSER`, `LAGRANGE_DB_SUPERPASS`, `LAGRANGE_DB_AUTOSTART` are read before their `AXONN_` names until 2026-12-31.
- `Lagrange.Platform.Migrations.migrate_moving/3` reads a contraction's `@moves`
  from its parsed source and takes only module names, so a `@moves` of tuples or
  atoms, or one quoted in a moduledoc, no longer stops setup (`deployment/FR-090`).

- `mix lagrange.db.preflight` reads `LAGRANGE_DB_AUTOSTART`, and
  `AXONN_DB_AUTOSTART` until 2026-12-31 with one line naming the new variable.

- `mix lagrange_kernel.upgrade` reads a product's `config/runtime.exs` and
  `apps/*/config/runtime.exs` on disk again; the old-names step no longer
  raises `{:badpattern, :missing_delimiter}` outside Igniter's test mode, and
  runs on an upgrade from before `aedf3ef4`.
- `mix lagrange_kernel.upgrade` runs the `leaves_out` step on an upgrade from
  before `3d575dda` and the layout step from before `cd5f4856`, their last fixes.
  It renames bare Jinja in `when:`, `that:`, `failed_when:`, `changed_when:`
  and `until:`, `register:` and `loop_var:` values and `.ini` host vars, and
  keeps the `AXONN_` names the product's `runtime.exs` reads in its host env
  files and Ansible sources (`platform/FR-080`). It reads the framework's
  `services.env` at the two refs, not the checkout's working tree, drops only
  the product's lines equal to the old framework pin, keeps and names those
  equal only to the new one, and names a product file that sets
  `lagrange_pin` or `lagrange_services_file` (`deployment/FR-053`); these
  steps run on an upgrade from before `5416057e`.
- `Lagrange.PlatformRowLevelSecurity.coverage/1` returns `unmigrated`, the
  declared tenant tables no migration creates, and `mix lagrange.rls --check`
  fails on them.
- `mix lagrange_kernel.upgrade` reads only `lib/` modules as products when it
  writes `leaves_out`, notices a product it cannot read or one that needs no
  `leaves_out`, and runs the `services.env` and playbook-gate steps only on an
  upgrade from before `cd5f4856`.
- `Lagrange.TestKit.Context.names/0` merges each installed package's
  `lagrange_given` app env between the built-ins and the product's config,
  a package over the packages it depends on (`testing/FR-310`).
- `mix lagrange_kernel.upgrade` also moves the framework's uppercase names
  in `ops/ansible` (`.yml`, `.yaml`, `.j2`, `.ini`) and `axonn-lima`, leaving
  the frozen and product names (`platform/FR-080`); writes each package's
  `ash_domains` per environment from the packages the product reaches; lists
  prose naming `lagrange.exs` through `Lagrange.Product.Wiring.prose_findings/1`
  (`platform/FR-079`); drops the `services.env` lines equal to the framework's
  and names the overrides (`deployment/FR-053`); and gates a generated host
  playbook in `mix precommit` (`deployment/FR-095`). `mix lagrange.host.playbook`
  is a gate step through `findings/1`.
- An `extensions` section's `leaves_out` names the default extensions the
  product omits on purpose; the boot warns only about the others
  (`platform/FR-072`). `mix lagrange_kernel.upgrade` names in it the
  default extensions a product's section omits, with a notice.
- `mix lagrange_kernel.upgrade` moves the Ansible names for a product whose
  pin already passed the first old-names step, so its `.j2` templates move too.

- A product names the framework checkout only in `mix.exs`, through a
  private `lagrange/1` that reads `LAGRANGE_PATH` first; the starter writes
  it with `--packages`. `mix lagrange_kernel.upgrade` moves a product off
  `lagrange.exs`: it rewrites the evaluations, drops the package config
  imports and writes the product-owned keys they gave that the product does
  not set, into `config/config.exs` or the environment's file (the
  packages' own suite wiring stays behind), takes the test migrations from
  `LagrangeTestKit.migration_paths/0` and deletes `lagrange.exs`.
  `Lagrange.Product.Wiring.findings/1` lists what is left. The installers'
  descriptions say what each does (`platform/FR-079`).
- `Lagrange.Platform.Repo`'s `init/2` is overridable; the kernel's
  `Lagrange.Platform.TestRepo` takes its connection from `LAGRANGE_TEST_DB_*`
  there, so a product's config need not name it (`platform/FR-079`).

### Breaking

- `lagrange_kernel/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

- `identity.payments` on `Lagrange.Product` moves to `billing.payments`.
- `Lagrange.Platform.Application.boot!/0`, `children/2`, `children/3`, `oban_config/1` and `oban_config/2` are gone. `{Lagrange.Platform, product: MyApp.Product}` and `Lagrange.Platform.oban_config/2` replace them, and `mix lagrange.upgrade` makes the move.
- `Lagrange.Mailer.Identity.parse/1` leaves the documented API, with no outside
  caller; a product reads `LAGRANGE_IDENTITY_FROM` through
  `Lagrange.Product.Runtime.config/2`.

- `Lagrange.Tenancy.download_export/2` takes `actor:` in place of `user_id:` and
  answers `{:error, :signed_out}` for no actor and `{:error, :refused}` for an
  actor it was not mailed to who is not a member (`platform/FR-094`).


- `Lagrange.Effects`, `Lagrange.Effects.Outbox` (with `Lagrange.Effects.Outbox.enqueue/2`)
  and `Lagrange.Effects.Workers.RunEffect` are gone: use `Lagrange.Outbox` and
  `Lagrange.Outbox.Workers.RunEffect`. Ship
  `priv/templates/migrations/move_jobs_to_the_outbox_worker.exs` and
  `move_the_old_slot_jobs_to_the_outbox_worker.exs` first; a job still waiting
  under the old worker name no longer runs.

- `Lagrange.Platform.Release.migrated/1` is internal; no product calls it.

- `Lagrange.Platform.Release.migrate/1` is `migrate/0`, and
  `Lagrange.Platform.Migrations.migrate_moving/4` is `migrate_moving/3`: a
  migration marked `@contraction true` names its data moves in `@moves [Module]`,
  each answering `report/0` with `{:ok, line} | {:error, line}`, and setup runs
  them before that contraction (`deployment/FR-090`).
- `mix lagrange_kernel.upgrade` across the commit that retires the `axonn`
  names rewrites the product's `services.env` keys, `ops/ansible` variables,
  `ops/host/*.env` host script variables, `AXONN_RELEASE_COMMIT` in `mix.exs`
  and the Caddyfile's framework variables to their `lagrange` names, and
  leaves `AXONN_DB_*` and `AXONN_AI_*` (`platform/FR-080`); the package's
  test config reads `LAGRANGE_TEST_DB_*` first. The rename table is in
  `lagrange_host`'s changelog.

- The starter product depends on `igniter` in dev and test, so the extension
  installers run in it; reads `DATABASE_URL` outside test; and its tests
  connect as `LAGRANGE_TEST_DB_USER`, `<app>_app` when unset. Its README
  names the gate step that installs, boots and runs it (`platform/FR-076`).
- The starter product keeps its host data: `ops/host.exs`, an inventory
  with one placeholder `platform` host, the Ansible pin and collections, so
  `mix lagrange.host.playbook` writes its playbook as generated
  (`platform/FR-076`).
- `mix lagrange_kernel.upgrade <from> <to>` renames `Lagrange.Effects` and
  its modules to `Lagrange.Outbox` and drops
  `config :lagrange_platform, :tenant_content_domains`, each only when the
  refs cross the commit that changed it; `Lagrange.Product.Upgrade` runs a
  package upgrader's steps that way (`platform/FR-075`).
- `mix lagrange_kernel.install` makes the project a starter product by
  editing it: missing deps, `mod` and `elixirc_paths` in `mix.exs`, missing
  keys in existing config files, the Ash and Ecto formatter imports; other
  files only when absent (`platform/FR-074`). `mix lagrange_platform.install`
  runs it. `Lagrange.Product.Installer` is what each extension's
  `<app>.install` task writes; `mix lagrange.gen.extension` scaffolds that
  task and its test, and the package now depends on `lagrange_kernel` and
  optional `igniter`. `Lagrange.Platform.Application.default_extensions/0`
  names the default set.
- `Lagrange.Platform.Repo.PoolSize.default/1` counts the queues Oban runs,
  the kernel's and extensions' gathered ones beside `config :<otp_app>, Oban`'s,
  so a product listing only its own queues no longer gets a pool short by
  every gathered slot.
- The `host.*` tasks of `lagrange_host` take `--json`, one
  `{status, item, detail, next}` object per line, and `converge`, `deploy`,
  `pg_upgrade` and `rollback` take `--dry-run`, which prints the host and the
  commands and runs none. A failing item names its next command, and the
  text output ends with `next: COMMAND` lines (`deployment/FR-096`).

- `mix lagrange.host.playbook` writes the product's host `site.yml` and
  `group_vars/all/extensions.yml` from its registered extensions: the
  kernel's roles, each extension's in registration order, each library's,
  then the product's `ops/ansible/roles/roles.exs`. `--check` names the
  files that differ (`deployment/FR-095`).

- The package is `lagrange_kernel`: billing moves to `lagrange_billing` and
  storage and assets to `lagrange_storage`; `lagrange_platform` depends on all
  three. `Lagrange.Platform.Application` moves here from
  `lagrange_model_access`. The kernel's domains are under
  `config :lagrange_kernel, ash_domains:`. `Lagrange.Platform.Supervisor` no
  longer starts the workspace session registry; `Lagrange.Storage.Extension`
  does. Without billing, `Lagrange.Tenancy.Tenant`'s `period_platform_tokens`
  counts the calendar month.
- `Lagrange.Tenancy.download_export/2` serves an export link's token: the
  archive's short-lived URL, with the download recorded. A product's
  `/exports/:token` route calls it; `Lagrange.Tenancy.Export` stays internal,
  so a product's layers check rejected the call the usage rules named
  (`tenancy/FR-031`).
- The starter's test repo connects as `<app>_app` and reads
  `LAGRANGE_TEST_DB_*`, the role `mix lagrange.db.roles` creates.
- `mix lagrange.doctor` (in `lagrange_model_access`, beside the boot) runs
  every boot check without starting the tree and prints one `ok|warn|fail`
  line each, or JSON with `--json`; `--env` and `--skip` choose the config
  and the checks (`platform/FR-073`). `boot!/0` runs the delegated CLI and
  stop-grace checks in the same list, so one raise reports them too.

- A product declaration's `extensions` section registers each
  `Lagrange.Extension`, in start order; without it the default set runs, and
  an empty one runs the kernel only (`platform/FR-072`). A module that does
  not implement the contract, or one named twice, fails compilation.
- `Lagrange.Platform.Kernel` holds the platform services' queues and crontab;
  `Lagrange.Platform.Config.jobs/0` reads them from it for one pin.
- `Lagrange.Storage.Extension` registers storage's Ash domains.
- `Lagrange.Platform.Migrations.paths/1` derives the layers from the
  registered extensions when `migration_apps` is unset and the product
  declares an `extensions` section; tenant content adds each extension's
  `tenant_content/0`.
- `mix lagrange.gen.extension APP` scaffolds an extension package.
- `Lagrange.Billing.Extension` registers billing: the `:billing_events`
  queue, the renewal schedule and the rates check (`platform/FR-077`). A
  product without an `extensions` section runs it; a section that leaves it
  out starts neither, `seed_plans/1` returns
  `{:error, {:extension_not_registered, Lagrange.Billing.Extension}}`, and the
  boot logs each default extension the section leaves out. The kernel
  provides `:metering`. The rates check is now named
  `Lagrange.Billing.Extension.rates`.

- `Lagrange.Platform.Application.boot!/0` loads the product declaration and
  refuses to boot when `config :lagrange_platform, product:` is unset or not a
  `Lagrange.Product` module, listing every failing boot check at once
  (`platform/FR-068`).
- `Lagrange.Platform.Application.children/3` starts
  `Lagrange.Storage.Repository.Guard` first, under the id `:repository_guard`,
  so a product that still lists the guard itself boots unchanged.
- `Lagrange.Platform.Config.product_name/0` defaults to the declared identity
  name instead of `"Lagrange"`; the MCP `serverInfo.name`, the admin root's
  `data-app` and the identity mail's brand read it (`platform/FR-103`). The
  sign-in banner shows `product_name:` when it is configured and no text
  otherwise.
- `boot!/0` also refuses to boot when `identity_base_url`, `identity_from` or
  the `Lagrange.Metering.Changes.DeidentifyTenantRecords, key:` (at least 32
  bytes) is unset, naming each key (`platform/FR-070`).
- Exchange rates move to `config :lagrange_platform, Lagrange.Billing, rates:`.
  The old `Lagrange.Billing.Rates, rates:` key is still read when the new one
  is unset, for one pin; when both are set the new one wins and the boot logs
  a warning naming the old key.
- The platform's sweeps (both passkey challenge expiry workers, the
  idempotency-key prune and the asset sweep) run on a new `maintenance: 1`
  queue, and the platform no longer declares `hosting_reconcile`
  (`platform/FR-071`). A product that keeps `hosting_reconcile` drains the
  jobs already enqueued there; elsewhere the next scheduled run goes on
  `maintenance`.
- An organization's data exports to one archive (`tenancy/FR-031`): a JSONL
  file per resource the purge removes, its stored objects and a manifest,
  never an attribute marked sensitive, mailed as a link that expires in 24
  hours; the archive is removed after 7 days. Owners request it through
  `Lagrange.Tenancy.request_export/1`, one at a time and once per 24 hours.
  Offboarding exports before the purge, which waits for it up to 6 hours
  (`tenancy/FR-032`); `config :lagrange_platform, Lagrange.Tenancy.Export,
  before_purge: false` turns that off.
- Row-level security (`platform/FR-078`): every tenant table carries a
  `lagrange_tenant` policy generated from its `tenant_content` key, and each
  Ash action sets its tenant for its transaction, atomic updates and
  destroys included. `mix lagrange.rls --enable | --disable | --check` and
  `config :lagrange_platform, :row_level_security` switch enforcement, off
  by default; `Repo.with_tenant/2` runs raw SQL for one tenant. The purge
  and the export read across tenants through
  `config :lagrange_resource, :system_repo`, a repo whose role bypasses
  row-level security, falling back to the platform repo.
- The tenant export pages each resource by its primary key, so a resource
  with no `id`, such as `Lagrange.Engine.RunCursor`, exports instead of
  failing the job (`tenancy/FR-031`).

### Breaking

- The kernel's config keys live under `config :lagrange_kernel`, not
  `config :lagrange_platform` (`platform/FR-068`): `product`, `ash_domains`,
  `identity_base_url`, `identity_from`, `admin_base_url`,
  `token_signing_secret`, `confirmation_link_on_screen`,
  `local_identity_email`, `operator_password_auth?`,
  `spend_bound_consulters`, `tenant_content_domains`, `dev_compose`,
  `row_level_security`, and the module keys `Lagrange.Platform`,
  `Lagrange.Platform.Drain`, `Lagrange.Mailer`,
  `Lagrange.Mailer.UnisenderGo.Credential`, `Lagrange.Tenancy.Tenant`,
  `Lagrange.Tenancy.Lifecycle`, `Lagrange.Tenancy.Export`,
  `Lagrange.Webhooks`, `Lagrange.Webhooks.Inbound`,
  `Lagrange.Metering.Bounds`, `Lagrange.Metering.PeriodSums`,
  `Lagrange.Metering.Changes.DeidentifyTenantRecords`, `Lagrange.Outbox`,
  `Lagrange.Accounts.ApiIdempotencyKey`,
  `Lagrange.Accounts.Notification.Telegram`, `Lagrange.Http.Destination`
  and `Lagrange.Verification.Resolver`. A template build no longer warns
  that `:lagrange_platform` is not available. The kernel's resources and
  domains, `Lagrange.Mailer` and `AshAuthentication.Supervisor` take
  `otp_app: :lagrange_kernel`; a product passes
  `shell_pipelines otp_app: :lagrange_kernel` once it moves its
  `ash_domains`. The starter and `mix lagrange_kernel.install` write the new
  keys.
- The kernel names no extension package (`platform/FR-067`,
  `platform/FR-072`). A package declares its extensions in its application
  env, `lagrange_extensions: [always: [...], default: [...]]`:
  `default_extensions/0` and `Lagrange.Platform.Config.jobs/0` list the
  installed packages' `default:` ones, sorted by application, and every
  `always:` one runs unregistered beside `Lagrange.Platform.Kernel`.
- `Lagrange.Platform.Application.children/3` no longer starts
  `Lagrange.Storage.Repository.Guard` first: storage runs it as a boot check
  before any child (`platform/FR-068`). Tracing, the drain's running stages,
  the flow-queue check and the interrupted-step resume come from
  `Lagrange.Engine.Kernel`; the observability supervisor from
  `Lagrange.Observability.Kernel`.
- Boot checks the engine contributes are named
  `Lagrange.Engine.Kernel.delegated_cli` and
  `Lagrange.Engine.Kernel.stop_grace`, not `delegated_cli` and
  `stop_grace`; pass those names to `mix lagrange.doctor --skip`.
- The `passkey` strategy takes neither `sign_in_action_name`, always
  `:sign_in_with_<name>`, nor `user_verification`, which `relying_party`
  sets: `:required` for `:admin`, `:preferred` for `:studio`. An extension's
  `children/1` receives its registered `options:` plus `oban:`.

- Removed, as nothing in Lagrange or its products calls them:
  `Lagrange.Accounts.ApiToken.vocabulary/0`,
  `Lagrange.Accounts.Organization.notification_preferences/2`,
  `Lagrange.Accounts.Organization.remove_member/2`,
  `Lagrange.Accounts.Organization.rename_organization/2`,
  `Lagrange.Accounts.VerifyEmailDomain.verification_window_hours/0`,
  `Lagrange.Operators.Checks.ActorIsOperatorAccount.operator_id/1`,
  `Lagrange.Tenancy.Plans.credits/1` and
  `Lagrange.Tenancy.Stranded.provision_in_flight?/1`.
- Host roles split by extension (`deployment/FR-095`): `lagrange_host` keeps
  the kernel's; hosting's, model access's and the browser's ship in their
  packages. A product drops its copies of `builder_platform`,
  `builder_storage`, `registry`, `buildtools` and the prewarm and browser
  parts of `runtime`, lists its own roles in `ops/ansible/roles/roles.exs`,
  and generates `site.yml` with `mix lagrange.host.playbook`. A roles path
  set by hand must name every package's `priv/ansible/roles`;
  `host.converge` and `bootstrap.sh` do. The budget asserts run from
  `databases`' `preflight` tasks, not from `site.yml`.
- `bootstrap.sh` and `pg-upgrade.sh` take the product root as `--root DIR` or
  `LAGRANGE_PRODUCT_ROOT` (else the git root, else the cwd) and read the
  release and playbook from its `ops/host.exs`. `bootstrap.sh` syncs to
  `~/<release>-host`; `pg-upgrade.sh --push` no longer reads `AXONN_PLAYBOOK`
  from `ops/host/product.env`.
- The `host.*` tasks print items: `host.probe`, `host.graders`,
  `host.pg_upgrade`, `host.converge` and `host.rehearse` end with an
  `ok|fail ITEM DETAIL` line instead of a sentence, and a failing task raises
  `TASK: DETAIL; next: COMMAND`. A script that matched the old prose reads
  the item line, or `--json`.

- `Lagrange.Effects.Run` is `Lagrange.Outbox.Run`, with `prune_cutoff/0`; the
  `effect_runs` table and the `effects` queue keep their names
  (`platform/FR-021`).
- The run retention age is read from
  `config :lagrange_platform, Lagrange.Outbox, retention_days:`, no longer
  under `Lagrange.Effects` (`platform/FR-026`).

### Deprecated

- Kernel keys still under `config :lagrange_platform` are read for one more
  pin, a `:lagrange_kernel` keyword list merging over the old one, and the
  boot warns once naming every such key (`moved_keys`).
  `Lagrange.Platform.Config.platform_keys/0` and `adopt_platform_keys/0`
  go after 2026-12-31.

- `Lagrange.Effects` is `Lagrange.Outbox`, and `Lagrange.Effects.Outbox` is
  `Lagrange.Outbox` too: list `Lagrange.Outbox` in
  `config :lagrange_platform, ash_domains:` and set
  `config :lagrange_resource, effects_outbox: Lagrange.Outbox`. Both old
  modules delegate until the next version, which removes them.
- `Lagrange.Effects.Workers.RunEffect` is `Lagrange.Outbox.Workers.RunEffect`.
  The old worker runs the jobs stored under its name until the next version.
  Copy `priv/templates/migrations/move_jobs_to_the_outbox_worker.exs` into
  the product's migrations with this version, and
  `move_the_old_slot_jobs_to_the_outbox_worker.exs` one release later,
  renaming `MyApp.Repo` to the product's repo. Roll back to an older version
  only after running the first one's `down`.
