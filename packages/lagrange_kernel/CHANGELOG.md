# Changelog

## Unreleased

- The starter product depends on `igniter` in dev and test, so the extension
  installers run in it; reads `DATABASE_URL` outside test; and its tests
  connect as `axonn_app`, the role the test template creates. Its README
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
  `data-app` and the identity mail's brand read it (`platform/FR-069`). The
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
