## Context

The proposal holds the measurements. Three causes sit underneath them.

1. Mix does not load a dependency's `config/*.exs`. Defaults kept there had to be
   copied into each product, first through `lagrange.exs` and then by the upgrader.
2. The platform's start sequence is exposed as parts, so each product and each test
   helper assembles it again.
3. The `axonn_*` names survive because the template's roles come from building
   `lagrange_kernel`, not from the product under test.

Elixir's practice points the same way. The Library Guidelines say to avoid
application configuration in libraries and keep defaults in code. Oban and Phoenix
take options through a child spec (`{Oban, opts}`). Tool settings belong in root
dotfiles such as `.formatter.exs` and `.gatehouse.exs`. `compile_env` is for values
that must shape compilation. `runtime.exs` may call compiled dependencies, and
`config.exs` may not.

## Goals / Non-Goals

**Goals:** a product's connection is one product definition, one child, one runtime
call and one test call. Each name has one source. The size of the connection cannot
grow unnoticed.

**Non-Goals:** those in the proposal.

## Decisions

### D1. The target shape

```elixir
# config/config.exs
config :lagrange_kernel, product: Reelsberry.Product, repo: Reelsberry.Repo

# config/runtime.exs
for {app, opts} <- Lagrange.Product.Runtime.config(Reelsberry.Product, config_env()),
    do: config(app, opts)

# application.ex
children = [
  {Lagrange.Platform,
   product: Reelsberry.Product, oban: [queues: Reelsberry.Media.Config.queues()]},
  ReelsberryWeb.Endpoint
]

# mix.exs
aliases: [test: "test --no-start"]

# test_helper.exs
LagrangeTestKit.start_platform(product: Reelsberry.Product)
```

The product keeps `runtime.exs` and adds its own settings below the call. Its own
Ash domains stay under `ash_domains`, because Ash's tooling reads that key, and the
platform adds the domains its extensions declare. `oban:` takes the overrides
`oban_config/2` already merges, so a product's queues and crontab add to the packages'. Alternative rejected: packages read variables at
boot themselves. That hides configuration from the file where Elixir developers look
for it.

The product appears in both `config.exs` and the child because code outside the tree
reads the config key. The child raises at start when the two differ (`FR-086/S3`).

### D2. The name table is data

`Lagrange.Product.Names` holds rows of `{setting, variable, required_in, default}`
and derives `role`, `provisioner_role`, `database` and `test_database` from the app
name. Kernel owns its own rows, and each extension contributes its rows through
`Lagrange.Extension.config_keys/0`. That callback already holds each key's schema and
default, and the boot already validates it, yet no package implements it. An option
gains `variable:`, which the readers drop before `Spark.Options` sees the schema. A
second callback would be a second list of the same keys. Kernel cannot know Hosting's settings, and Reelsberry should not
see them. The starter, doctor and `Runtime.config/2` read the gathered rows.
`lagrange_host` and `lagrange_test_kit` do not depend on kernel, so neither calls the
table at compile time. `mix lagrange.host.playbook` lives in kernel and hands the rows
to `LagrangeHost.Playbook.derive` as data, and the kit reaches kernel as D5 says.
Overrides are options on the product DSL, so a departure from a derived name is
visible in the product definition. Alternative rejected: a name function per package,
which is how the names diverged.

Each variable falls into one of four groups.

| Group | Name | Example |
|---|---|---|
| Ecosystem convention | Unchanged | `PORT`, `DATABASE_URL`, `SECRET_KEY_BASE`, `PHX_HOST`, `POOL_SIZE`, `OTEL_*`, `ANTHROPIC_API_KEY` |
| Platform setting | `LAGRANGE_*` | `REELSBERRY_BASE_URL`, `IDENTITY_BASE_URL` to `LAGRANGE_BASE_URL`; `AXONN_SANDBOX_*` to `LAGRANGE_SANDBOX_*` |
| Product's own setting | `<APP>_*`, read by the product | `AXONN_SALES_CONTACT_URL` |
| Generated-app contract | Unchanged, written only by `lagrange_hosting` | `AXONN_SECRET_KEY_BASE`, `AXONN_PREVIEW_FRAME_ANCESTORS` |

A host runs one product, so a product prefix on a platform setting adds nothing.

`AXONN_DB_*` needs care. Axonn's `config/test.exs` warns that on the production host
it is the tenant cluster, and that `AXONN_DB_PASSWORD` belongs to a generated tenant
app. Treating it as an old spelling of `LAGRANGE_DB_*` would point Axonn at the wrong
cluster. So the host-side reads become `LAGRANGE_TENANT_DB_*`, and the variables
written into a generated app stay as the contract.

### D3. Each key gets one of three homes

| Kind of key | Home | Example |
|---|---|---|
| Has a default | The package's code, third argument of the read | engine stage runner, readers, lifecycle participants |
| Product fact read at run time | The product definition or a child option | domains, extensions, queues |
| Product fact that shapes compilation | `config.exs`, as few as the compiler demands | `repo` |

Packages hold 46 `compile_env` reads. 3 are Gatehouse reading its own tool config and
stay. 14 are in kernel, engine, resource and storage, the packages every product
compiles. 29 are in web kit, hosting, model access, app and admin kit. Each of the 43
moves to a run-time read unless the compiled code differs by its value. Engine ports
in `meter.ex` and `workspace.ex` are read through `Application.get_env` or
`:persistent_term` at the start of the child. Task 1.1 sorts Reelsberry's keys before
the rest. A default that needs a package below the reader goes through `config_keys/0`
of the package that owns it. The engine cannot name `Lagrange.Platform.Ports.Store` in
`lagrange_model_access`, so model access declares that default. Task 1.2 proves one row
reads at boot. Reelsberry fills none of the 62 behaviours and still configures six engine
ports, framework naming framework, which is what this erases. A package's default domains go in its `application/0` `env:`, since a
dependency's app env reaches the product and its config files do not. That is what lets
`mix ash.codegen` and `stale_ash_domains` keep working with the product's rows gone, and
task 1.2 proves it. `Lagrange.Product.Installer` stops writing defaults into
`runtime.exs`, which is the opposite of this table (`platform/FR-074`). The ceiling
starts at what task 1.1 measures, with
a target of at most 8 framework keys for Reelsberry. Axonn gets no number yet. Its
192 keys include real product facts for Hosting, such as sandbox limits and routing,
and those move to the product definition or stay with a reason. Task 1.3 measures
them. A key that cannot leave is recorded with its reason.

Alternative rejected: a shared config module products import. It is `lagrange.exs`
again under another name.

### D4. `Lagrange.Platform` replaces the assembly functions

`Lagrange.Platform` is a supervisor in `lagrange_kernel`. The name is free today, since
`Lagrange.Platform.*` is only a namespace, and the module has nothing to do with the
`lagrange_platform` compatibility package. Its `init/1` runs the boot checks, then starts
what `children/3` starts today, the repo included, in the same order under
`:one_for_one`. `Lagrange.Platform.Supervisor` stays as the kernel extension's child.
`Lagrange.Platform.Application.boot!/0` and `children/3` leave here, and the upgrader
rewrites each product's call when it takes the pin. Its `check!/1` and `diagnose/1` stay, since the
doctor and the release call them. Nothing keeps the removed functions alive for
compatibility, since each product moves through its pin. `start_platform?` goes.
The child takes no `leave_out:` option. The DSL's `leaves_out` already names what a
product goes without, and a second spelling of one fact would be a defect.

Axonn sets three constraints, and this shape meets them.

- Its caches must outlive Oban. They stay as ordinary children ahead of the platform
  child. The Axonn port's first task confirms that none of them needs the repo or PubSub at start.
- Its recorder and watcher registries come after the platform. They stay as ordinary
  children after it.
- Many of its tests read `Axonn.Application.oban_queues/0`, and one reads
  `oban_config/2` over a production config. So `oban_config/2` moves to
  `Lagrange.Platform` as a public read rather than being deleted. Axonn's filter on
  the Hosting domains goes away, since domains now derive from extensions.

### D5. The test entry wraps `start/1`

The two products test differently today. Reelsberry sets `start_platform?` to false
and builds the tree in its helper, so the kit can give the repo its database first.
Axonn lets its `Application` start the tree against a named database. `LagrangeTestKit.start_platform/1`
makes one standard from these. The kit gives the database first, then starts the
product's application, and platform fakes stop being config keys. A product's own
fakes (Axonn's 20 `config :axonn` test keys) stay in its config, since they are product
facts.

Three mechanics make that order work.

- `mix test` starts the application before the helper runs, so a `test` alias passes
  `--no-start`. The starter and upgrader write the alias, and a `Wiring` finding names a
  product without it (`FR-920/S3`). Task 1.2 proves the alias reaches an umbrella's child
  apps. If it does not, the fallback is one key in `config/test.exs`,
  `config :lagrange_kernel, deferred: true`, which makes the child start nothing until
  the kit asks.
- The kit has no dependency on kernel, and kernel's suite depends on the kit, so adding
  one would make a Mix cycle. The kit dispatches at run time with `no_warn_undefined`,
  as it already does for `Lagrange.Platform.Standalone`. It calls one kernel function,
  `Lagrange.Platform.Suite.prepare/2`, which builds the template and gathers each
  extension's fakes.
- An extension names its fakes through a new optional callback, `suite/0`. `prepare/2`
  writes those and the call's overrides under one key the kit owns,
  `config :lagrange_kernel, Lagrange.Platform.Suite`, before the application starts. The
  child merges that key over its options, so no product's config holds it.

The kit reads the repo's own config to build the template, and the role goes into the
template's fingerprint, so `FR-921/S2` needs no extra lock. `axonn_test_roles` and the
old labels leave `database.ex` once no run uses them.

Each package's own suite calls the same entry with its own repo. `TestRepo` gets the
role `lagrange_kernel_app` by the same derivation.

### D6. The connection ceiling counts framework keys

The connection ceiling in `FR-089` counts framework keys only. `testing/FR-293` already
holds internal references, and naming a public or extension module is the surface being
used as meant. A framework key is a `config` call on an app that holds an `api.snapshot`,
or a key under a product's app whose name is a framework module. The step follows
`Gatehouse.Steps.step(:tier)`, including its pass-and-print when a count falls.

An earlier draft of this change also made every module carry a tier, on the claim that
untagged modules already count as internal. That is false. `Gatehouse.Graph.References.tier/1`
gives an untagged module with a text moduledoc `:public`. Flipping that default is a
breaking event of its own for about 1,000 modules, so `state-the-public-surface` holds it.

### D7. Enforcement of each rule

| Rule | Mechanism |
|---|---|
| Names have one source | `FR-084` test, plus the old-name gate over `packages/` and `ops/` |
| Defaults stay in packages | `FR-085` boot test on the generated starter, in `Lagrange.Product.Wiring` findings |
| One entry | Removing the old functions makes a stray call a compile warning, which `compile --warnings-as-errors` in `precommit` and the canary fails |
| Test alias present | `Lagrange.Product.Wiring` finding |
| Connection only shrinks | A `prepush` step with the product's ceiling file |
| Upgrades finish | Non-zero exit from `mix lagrange.upgrade` |
| Playbook matches the table | `mix lagrange.host.playbook --check` |

### D10. The product definition takes what config still holds

`pipelines:`, `participants:` and `event_sinks:` are product facts held as keys, so they
join the DSL: `engine do pipelines ...; event_sinks ... end` and `tenancy do participants
... end`. `payments` leaves `identity` for `billing do payments ... end`. `product_name`
goes, since `identity.name` holds it (`auth_overrides.ex:127`). `Lagrange.Extension` stays
a behaviour. It has seven implementers, all package authors, and a Spark DSL would add
compile weight for none of them. `tenant_content/0` has no implementer and leaves it.

### D8. Dependency resolution gets a spike, not a decision

Three `lagrange/1` copies per product remain legal under `FR-079`. A spike tries
`git:` with `subdir:` on Reelsberry and records whether sibling path dependencies
survive it. A registry needs hosting decisions that this change does not take. The
result goes into a separate change.

Spike result: sibling path dependencies do not survive `git:` with `subdir:`. On Reelsberry
at 7074 each git dependency gets its own clone, so `path: "../x"` resolves into a different
clone per parent and `mix deps.get` exits 1 with `Dependencies have diverged` (9 apps). It
builds only when the umbrella root lists all 17 reached packages with `override: true`, at one
full clone per package (1.3G of deps), which is not a smaller connection than `lagrange/1`.
`lagrange/1` stays; no separate change opened.

### D9. Each suite hook moves to the package that owns its concept

The rule is the one this change uses throughout. A part moves if it names no product
concept and a second product would need it, and it goes to the lowest package that owns
the concept.

| Hook | Lines | Names | Moves to | Default |
|---|---|---|---|---|
| Network guard | 79 | Req and hosts | `lagrange_test_kit`, with `req` optional | On |
| Watchdog | 214 | ExUnit events | `lagrange_test_kit` | On |
| Sandbox reaper | 135 | Sandbox containers | `lagrange_hosting`, through `suite/0` | On where Hosting is registered |
| Database sweeper | 120 | `sandbox_*` databases | `lagrange_hosting`, through `suite/0` | On where Hosting is registered |
| Tiers | Short list | Tags | Stays a `start/1` option, since a suite's tiers are its own | Declared tiers |
| `after:` | Product seeds | Axonn's seeds | Stays a `start/1` option | None |

`start_platform/1` accepts every `start/1` option, and `guard: false` or a module
replaces any hook. `AXONN_NETWORK_GUARD` becomes `LAGRANGE_NETWORK_GUARD`. The sweeper's
guards stay with it, never under a partition or on the shared server. The hosting hooks
follow the `Mix.env()` guard its two test-kit modules use today, and moving that pattern
out of `lib` is a separate change.

Alternative rejected: leaving all four in Axonn behind `start/1` options. Reelsberry runs
with no guard or watchdog today, so a second product already goes without them.

### D11. What sections 1 and 8 found

Task 1.1 measures Reelsberry at 52 distinct paths on 72 sites (`sort-reelsberry-keys.md`).
After the move it sets 5 framework keys. Task 1.3 measures Axonn at 222 distinct paths on
317 sites and 88 literal runtime names (`sort-axonn-keys.md`, `sort-axonn-variables.md`).
The proposal's 192 and 95 did not reproduce, and these tables replace them.

These corrections to the plan follow from those reads.

- `AXONN_DB_*` has three meanings, not one. On the production host it is the tenant
  cluster (`config/runtime.exs:598,696`, `ops/ansible/templates/axonn.env.j2:22,23`). In
  test, CI, dev and compose `AXONN_DB_HOST` and `AXONN_DB_PORT` name the platform's test
  server (`config/test.exs:122,125`, `ops/ci/env.sh:8,9`). In a generated app it is the
  contract. So the host-side reads become `LAGRANGE_TENANT_DB_*`, the test and CI reads
  become `LAGRANGE_TEST_DB_*` and `LAGRANGE_DB_*`, and the contract stays.
  `Upgrade.rename_old_names` keeps `DB_` frozen, because no text rule can tell the three
  apart. The Axonn port decides each place from `sort-axonn-variables.md`.
- `AXONN_DB_SUPERUSER` and `AXONN_DB_SUPERPASS` fit no group alone. `superuser_config/2`
  works on the server its caller names, so the caller chooses the variable: the platform
  reads `LAGRANGE_DB_SUPER*` and tenant provisioning reads `LAGRANGE_TENANT_DB_SUPER*`.
- `AXONN_SANDBOX_DB_PASSWORD` is persisted in escrow (`old_names.tsv:193,194`), so it stays
  frozen. It is a stored credential's name, which no boot reads under the new name.
- `AXONN_SALES_CONTACT_URL` feeds a framework key, `:lagrange_billing, :sales_contact_url`.
  D2's table lists it as a product's own setting. It stays Axonn's to read, and billing
  takes the value as its key.
- `Lagrange.Engine, :resources` is a compile read that feeds the Ash DSL
  (`engine/host.ex:26,62`, `thread.ex:26`), so D3's claim that engine ports in `meter.ex`
  and `workspace.ex` become run-time reads does not cover it. `resources` stays compile-time
  with a recorded reason. The ports proper are read at run time.
- Compile-time credential environment names and the admission cap are compile reads by
  design, and `sort-compile-env.md` records each one that stays with its reason.
- A package's domains leave the config files, so Ash's `validate_config_inclusion?` check
  would warn when a package compiles. `Lagrange.Domain` turns that check off, since a package
  declares its domains in `application/0`. A product's own `use Ash.Domain` keeps the check.
- `mix ash.codegen --check` runs against a product's dev repo. Under `MIX_ENV=test` the
  resources point at the test repo, so its verdict there means nothing.

Task 1.2's verdicts, all run on a copy of Reelsberry at `7074cd7` built against this tree.

- The alias reaches an umbrella's child. With `aliases: [test: "test --no-start"]` in
  `apps/reelsberry/mix.exs` and Reelsberry's root alias shelling into each child, `mix test`
  ran the helper with `:reelsberry` loaded and not started, `:ash` and `:oban` not started,
  and the kernel loaded. `Application.ensure_all_started(:reelsberry)` then started 106
  applications and the test passed. D5's fallback key is not needed.
- `:lagrange_storage`'s domains moved to `application/0` `env:` with the config row gone.
  `Lagrange.Config.ash_domains/0` holds `Lagrange.Assets`, and `MIX_ENV=dev mix ash.codegen
  --check` exits 0 with no inclusion warning.

- A stand-in for `Runtime.config/2` loads `Reelsberry.Product` from `runtime.exs` in a built
  release. `MIX_ENV=prod mix release` exits 0, and at boot `runtime.exs` read the identity name,
  the registered extensions and each `config_keys/0` row. The applications are already loaded
  there, since `Application.spec(:lagrange_model_access, :vsn)` answers.
- Model access declares the `:store` port through `config_keys/0`. With `store:` gone from the
  copy's config, `Lagrange.Engine.Config.port(:store)` in the release answers
  `Lagrange.Platform.Ports.Store`. No package needs a dependency on the package below it.

Decisions section 2 took in place of a question.

- `provisioner_role` answers `lagrange_provisioner` unless a product declares another. The
  role already names no product, and deriving it would rename a role on a running tenant
  cluster for nothing. D2's derivation holds for `role`, `database` and `test_database`.
- The table reads `use Lagrange.Product`'s compile-time app, so `Runtime.config/2` needs no
  loaded application to find it. It loads the app's dependency closure itself, since
  `installed_extensions/1` looks at the loaded applications.
- `config_keys/0` takes a `nil` key for an option directly under the app, and an option takes
  `parse:` beside `variable:` and `required_in:`.
- The repo key is `config :lagrange_kernel, :repo`, as D1 draws it, read at compile time by
  `Lagrange.Resource.PlatformRepo`.
- A package suite's role is `lagrange_kernel_app`, which `Template.build/3` hands to the
  package's test repo as `LAGRANGE_TEST_DB_USER`. `LagrangeTestKit.start/1` puts the first
  repo's username in the template's name.

Decisions section 3 took in place of a question.

- **`Invariants after_transition` and `Waiting enabled` now default to off, as the starter
  holds them.** `sort-axonn-keys.md` marks them as suite values, and Axonn's production relies
  on `true` today. The Axonn port must add `config :lagrange_engine, Lagrange.Engine.Invariants,
  after_transition: true` and `config :lagrange_engine, Lagrange.Engine.Waiting, enabled: true`,
  or it loses both silently. Reelsberry takes the same change to off.
- `Runtime stop_grace_ms` keeps its code default of 20_000 and departs from the starter's
  10_000. Model access's graces default to 15_000 together, and `verify_stop_grace!` raises at
  boot unless `stop_grace_ms` is above them. The starter's row goes in task 3.5, which corrects
  the value it held.
- `tenant_source`, `effects_outbox` and `operator_access` live in kernel's `env:` and are read
  through `Lagrange.Config.seam!/2`, a `:lagrange_resource` value first. Resource names no
  kernel module in its code, and a product or the resource suite can still set one. The
  call names the app so the config-keys registry sees a literal read.
- Hosting lists its extension under a new `optional:` kind in `lagrange_extensions`. It runs
  only when registered, so `default:` would have added it to `default_extensions`, to the
  job queues of `jobs/0` and to the upgrader's `leaves_out`.
- `ash_domains/0`, `ash_domains/1` and the gathered keys share one narrowing. An application
  with `default:` or `optional:` extensions stays out when the section registers none of them
  and it has no `always:` one. A product with no section keeps every application except one
  with only `optional:` extensions.
- `Lagrange.Tenancy.Lifecycle` gathers in alphabetical app order with no ranks. Reading every
  participant's callbacks, only `offboarded`, Accounts then Metering, binds an order, and that
  order is inside kernel's own list. `config :lagrange_kernel, Lagrange.Tenancy.Lifecycle,
  participants:` replaces the list for a product that needs another.
- The pool counts a package's holders through a gathered `connection_holders` key of
  `{module, function, args}`. An env keyword default on `StageRunner` would be wiped by a
  product's override of that key, and removing the marker from its row would then count no
  slots. `holds_connections?` still counts for the product's own `otp_app` entries.
- `Lagrange.Engine.Config.pubsub/0` defaults to `Lagrange.Engine.PubSub`, and
  `Lagrange.Engine.Supervisor` starts it, so the default names a process that runs.
- Pipeline errors keep their `:*_unconfigured` atoms, which now mean a nonsense value only, so
  no API changes for a word.
- The upgrader writes no package domain row. S5's derivation now comes from the `.app` env of
  whichever packages the environment loads, so `package_domains/1` in `Upgrade.Layout` went.
- The installer reports a key that is `required: true` or has `required_in:`, and has no
  default, with an Igniter notice. An unmarked key with no default is optional, as the storage
  object keys are.
- `Gatehouse.Config.ash_domains/1` loads the app first, since a task that runs before
  `app.config` otherwise reads an empty env now that the row left config.
- `tenancy_names_no_participant` permits `tenancy/tenant.ex` through a row in `ops/seams.exs`.
  The third-argument defaults of its two compile reads name `Lagrange.Accounts.Membership` and
  the metering calculation, as atoms. A row in the kernel's own config does not reach a product,
  and hiding the names behind another module would keep the dependency and lose the check.

Decisions section 4 took in place of a question.

- `suite/0` answers `config:`, `{app, key, value}` rows, and the hooks `reaper:`, `sweeper:` and
  `storage:`. A row's value a package ships in its `.app` counts as unset, so Swoosh's shipped
  `api_client` does not outrank the kernel's fake.
- `Lagrange.Platform.tree/3` stays `@doc false`; it is what the child starts and what a test
  compares the running order to. The boot checks and the default adoption run in `verify!/0`.
- The kit starts the repo for migrations only (`start_repos?: false`). The application starts it
  again as the platform's first child, so the pool's options are the product's.
- A package's suite takes `Lagrange.Platform.Test.FixtureProduct`. `lagrange_test_kit_web` has its
  own, since its suite needs an inbound route the fixture lacks.
- `oban:` on `start_platform/1` merges over `testing: :manual`. The packages that run the
  `Flows.Queued` fixture pass `queues: [commands: 1]`.
- `not_in:` on a `config_keys/0` row keeps it out of an environment. The repo's `DATABASE_URL` row
  is `not_in: [:test]`, so a suite never takes its repo from a developer's shell.
- `--no-start` stops Logger, and a restarted Logger forgets `config :logger, level:`, so the kit
  restores the level.
- The starter's `.eex` files with no substitution left became plain files.
- `Wiring.findings/1` reads the `test` alias in the `mix.exs` beside each `test/test_helper.exs`, so
  an umbrella root that shells into its apps is not itself a finding.

Decisions section 5 took in place of a question.

- A row's old name sits beside its new one as `former:` on `config_keys/0`, with `<APP>` standing for the product, so a package names no product and the old-name gate sees no literal.
- The platform row for the token secret is `LAGRANGE_TOKEN_SIGNING_SECRET`. The generated app's own `TOKEN_SIGNING_SECRET` stays, since it is that app's variable.
- `LAGRANGE_DEIDENTIFICATION_KEY` and `LAGRANGE_STORAGE_ROOT` keep their shipped names over the sort table's longer ones.
- Hosting contributes only the tenant cluster's rows. Axonn's `runtime.exs` reads the other `AXONN_SANDBOX_*` names, and their rows land with the Axonn port.
- The tenant password has no row, since `AXONN_SANDBOX_DB_PASSWORD` stays frozen and the product reads it.
- `lagrange_env_extra_variables` holds a `LAGRANGE_*` name a host writes outside the table. Its default is the two provisioner names read at bootstrap, `LAGRANGE_DB_SUPERUSER` and `LAGRANGE_DB_SUPERPASS`.
- The read-back runs only when the playbook passes rows, so a product with no generated rows converges as before.
- A rename's overlap is a wrapper template and a role filter. A comment in the env file records the serving release the overlap began under, and the old names leave on the first converge after `deployed/current` changes. A rollback past that converge finds only the new names.
- An inventory's `axonn_*` key is no environment variable, so `base/tasks/old_names.yml` keeps reading it as a window row owned by `port-the-products-to-the-standard-connection`.
- The escrow's old Healthchecks key and an alerting secret under its old file name are no longer read. The first fails the converge on the missing key, and the second fails naming the file to rename.
- `old_names_read` fails any `AXONN_` in a package's `lib`, `config`, `priv` or `mix.exs` outside `lagrange_hosting`, whatever row covers it, unless the row's reason starts `not a read:`. That is one regex in place of a list of read forms.
- `old_names_window_rows` fails a window row that names a variable or no owner, so the oracle of task 5.2 stays true.
- The unset de-identification key reports `LAGRANGE_DEIDENTIFICATION_KEY` at boot, since that variable is now the key's config name under `platform/FR-070/S2`.
- `deployment/FR-099` and `testing/FR-292` are removed and re-added under the same id, since a MODIFIED block cannot drop a scenario. `deployment/FR-121` keeps its scenarios and says a variable moves under `deployment/FR-123`.

Decisions section 7 took in place of a question.

- A suite's `:pipelines`, `:event_sinks` and `:participants` keys stay as a suite's replace seam, read ahead of the definition. A product's own are moved by the upgrade from every config file but `test.exs` and `runtime.exs`, so a suite's replacement survives and no fact holds two names outside a test.
- A value in config wins over one the definition already states, since config won before the upgrade. The move keeps what the product was showing.
- `AuthBrand` answers the sign-in banner at run time, because `use AshAuthentication.Phoenix.Overrides` fixes a value at compile time. `NamedProduct.named/1` replaces `product_name:` config in tests.
- The upgrade's defaults table is each package's `.app` env (`shipped`) plus the extensions' `suite/0` rows (`suite`). `suite` rows go from `config/test.exs` only. `ash_domains` compares as a set.
- `{:lagrange_resource, :repo}` and `:start_platform?` are former keys the upgrade drops. `username password hostname port database pool pool_size` leave `config/test.exs`'s repo row, since the suite connects as the name table's role.
- `Lagrange.Platform.TestRepo` becomes the product's repo in its sources, and an adjacent duplicate `Sandbox.checkout` collapses.
- A helper is rewritten only when its `after:` holds only the hand-built platform tree. A helper with work of its own fails the upgrade with its file and line, and leaves that file as it was. Axonn's is one, and port task 3.4 handles it.
- In a test, `boot!()` becomes `verify!()`. In `lib/` it goes. A `start_platform?` put_env, the way a sub-VM asked for a real boot, becomes `Lagrange.Platform.Suite.prepare(P, app: :x)`, so `prepare/2` without `:migrations` has no `build`.
- `Lagrange.Platform.DataCase`'s repo is `{Lagrange.Platform.Config, :repo}`, through a new `{module, function}` form in `LagrangeTestKit.DataCase`.
- A `subject:` string naming `Lagrange.Platform.Application.oban_config/` moves with the call, because `mix prepush` reads it.
- Sources are included from `apps/*` as well as `Mix.Project.apps_paths/0`, so the step sees an umbrella from whichever project runs it.
- The step keys to commit `e44ff055`, the plan's base.
- `platform/FR-103` holds no second name, and `platform/FR-079/S2` names `LagrangeTestKit.start_platform/1` in the helper. Both are in this change's delta.
- 7.1's oracle excludes the product's own `/exports/:token` route. The web kit now mounts it (port task 2.2), so the route is shadowed and its test redirects to sign-in. The upgrade leaves the route in place, since deleting a product's controller is the port's call. The oracle removes those three lines by hand on the copy and runs `mix prepush` there.

- **The test kit names the kernel under a `reaches` row.** The kit does not declare the
  kernel, and the kernel's tests depend on the kit. It names `Lagrange.Platform.Standalone` and
  `Lagrange.Platform.Suite` by literal alias, and a row in `ops/layers.exs` holds the reason.
  The engine does not reach the kernel. FR-067 and the layer gate read a literal `Module.concat`
  as a name, so the edge stays visible to both.
- **Umbrella globs are written `Path.join(["apps", "*", ...])`.** FR-056/S2 forbids a string
  literal naming `apps/`, and this is the form the package already uses.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Lagrange.Product` Spark DSL | Adopted for D1 and D2 overrides. |
| `Lagrange.Product.Upgrade.Layout` | Adopted. It gains removal of default-equal keys. |
| `Lagrange.Product.Wiring` | Adopted. It gains the default-key finding. |
| `LagrangeTestKit.start/1` | Adopted. D5 wraps it. |
| `mix gatehouse.tier` and its ceiling file | Adopted as the model for the connection ceiling. |
| `Gatehouse.Graph.Contexts.normalize/1` | Adopted. It already takes a list, so inline contexts need only the loader. |
| `mix lagrange.host.playbook --check` | Adopted for `FR-122`. |
| `old_names.tsv` | Adopted as the old-name gate's table. |
| `Lagrange.Config` in `lagrange_resource` | Rejected as the home for `Names`. It handles per-process config, a different job. |
| Mix `Config.Provider` | Rejected. It runs only in releases, and dev and test need the same call. |
| Hex or a private registry | Deferred to the D8 spike. |
| The playbook's generated `old_names` role, already in Axonn's `site.yml` | Adopted for the one-deploy overlap in `FR-123`. |
| `testing/FR-293` | Left to count internal references, rather than a second count here. |
| The extension contract (`Lagrange.Extension`, `Extension.get/2`, `gathered/1`) | Adopted. `config_keys/0` gains `variable:`, and the contract gains `suite/0`. |
| `api.snapshot` | Adopted to decide which apps are framework apps. |
| `Gatehouse.Steps.step(:tier)` | Adopted as the model for the connection ceiling's step. |
| `oban_config/2`'s overrides | Adopted as the child's `oban:` option, rather than a new `queues:`. |
| The kit's `no_warn_undefined` dispatch | Adopted for reaching kernel from the kit. |
| `packages/lagrange_host/test/old_names_test.exs` and `ops/test/gates/old_names_test.exs` | Adopted as the homes of `FR-123`'s tests. |

### Decisions from the rework

- A deploy holds every name of a rename at one value. Names that differ stop the converge, naming them and no value (`RenameConflict` in `release_env.py`).
- A generated secret's former file stays for a rollback. The new name adopts its value, and two files that differ stop the converge.
- `Runtime.config/2` has no fallback to a former name. FR-123/S1 forbids the read, and a converge runs before the deploy.
- The admin host's default is at its reader, `IdentityUrl.admin_default/0`. `PORT` is not required. A generated app's `AXONN_*` writes stay, since FR-121 requires them.
- `Lagrange.Platform` takes `:domains`. A product that named its domains keeps them through the upgrade, so an upgrade schedules no new work. An extension's triggers count only when the extension participates.
- `diagnose/1` adopts defaults as `verify!/0` does. The doctor and the boot give one answer, and a release's setup unit runs the same call.
- The upgrader changes only what it can prove. `storage:` and `objects:` stay on the kit call, unproven options stay, a `.app` option is pruned at key level only, and a suite-derived row counts as redundant only for a suite on the kit.
- A moved fact overwrites a differing value on the definition, since config won before the upgrade.
- `test --no-start` is written only for an app whose helper reaches the kit. Several products resolve through `config :lagrange_kernel, product:`.
- A suite's database belongs to a run by a mark under the build path, keyed by OS pid, and the sweep takes one only when that pid has exited. It leaves every unmarked database alone.
- Migrations resolve from the product's apps, not from the working directory. A product with no section migrates the layers of the extensions it runs.
- The engine always starts its own pubsub. `reaches` lives in `ops/layers.exs` with a reason per row.
- `Plugs.Health` answers status and body only.

## Risks / Trade-offs

- [Compile-time keys resist moving and the key count stays high] → Task 1.1 measures on Reelsberry first. A key that stays gets a recorded reason.
- [`Runtime.config/2` fails inside a release boot, before applications start, or cannot load a Spark product module there] → Task 1.2 proves it on a scratch release before any package moves, and task 2.2 boots a real one. The call stays free of `Mix` and of started applications.
- [`--no-start` does not reach an umbrella's child apps] → Task 1.2 tries it first. D5 records the one-key fallback.
- [A package's `env:` domains stay listed in a product that compiles the package and never registers its extension] → `Lagrange.Config.ash_domains` narrows them to registered extensions, which replaces Axonn's own filter. Task 1.2 checks `mix ash.codegen --check` against it.
- [The guard fails Reelsberry tests on their first run under it] → The Reelsberry port in `port-the-products-to-the-standard-connection` stubs or tags each one. It is a finding, not a regression, and `LAGRANGE_NETWORK_GUARD=record` lists them first.
- [The canary reports both products red between landing and each upgrade] → `testing/FR-295` reports and does not fail a push, so this does not block. The report is expected until task 9.1.
- [Run-time reads of ports cost time on a hot path] → Read at child start into `:persistent_term`, and compare the sweep timing from `engine/FR-546` before and after.
- [A local dev database's tables are owned by `axonn_app`] → `mix lagrange.db.roles` creates the new role, and the upgrader's report gives the `REASSIGN OWNED` statement. This is the one manual step, and it is listed in `UPGRADING.md`.
- [A deployed host loses a variable] → Both names are written for one deploy, and the doctor reports strays.
- [The tier codemod hides a module a product uses] → It reads both products' references first and reports them rather than guessing.
- [A rename points Axonn at the tenant cluster instead of the platform's database] → `AXONN_DB_*` gets its own table row and never maps to `LAGRANGE_DB_*`. `deployment/FR-122/S3` tests it, and Axonn's production deploy waits for a dry run of the playbook.
- [Starting the platform as a nested supervisor changes restart behaviour] → Children keep their order and `:one_for_one`. A child that exhausts the nested limit now restarts the platform before it reaches Axonn's top supervisor. Task 4.1 asserts the shutdown order, and Axonn's drain test covers the rest.
- [Axonn's suite gets slower or breaks when the kit gives the database first] → The Axonn port compares the full suite's time before and after. A real regression stops the wave and comes back as a design change.
- [Axonn's production host carries generated apps, so a bad variable move has customers behind it] → Reelsberry moves first. Axonn's deploy needs the owner's yes, a playbook dry run and `mix lagrange.doctor --env prod` first.
- [Reelsberry and Axonn cannot move on the same day] → Each moves on its own pin bump, so a product stays on the old API until its upgrade.

## Migration Plan

1. Build the entries next to the old functions on a branch and prove them on Reelsberry at a path dependency.
2. Land Lagrange with the upgrader, the removals and the gates.
3. `port-the-products-to-the-standard-connection` runs the upgrade and both deploys in each product, and holds its rollback.

Rollback of this change is the previous Lagrange commit, since no product has moved when it lands.

## Open Questions

- Does `git:` with `subdir:` keep path dependencies between packages working? The D8 spike answers it, and no task here depends on it.
- Does `--no-start` in an alias reach an umbrella's child apps? Task 1.2 answers it, and D5 holds the fallback.
