# lagrange_hosting usage rules

- Install hosting with `mix igniter.install lagrange_hosting`, then name the
  port in its `options:`. Register hosting only in a product that generates
  applications:
  `extension Lagrange.Hosting.Extension, options: [product: MyPort]`. A product
  that hosts nothing leaves it out and gets no hosting process, queue,
  schedule or route.
- `MyPort` implements every callback of `Lagrange.Hosting.Product`. Hosting
  reaches the product only through it; never call a product module from code
  that runs inside hosting.
- Configure hosting under `config :lagrange_hosting`, never under the product's own app.
  Hosting reads no OS environment while serving (`platform/FR-070`): map
  each deployment variable in the product's `config/runtime.exs`: `AiGateway`
  `:anthropic_key` and `:openai_key`, `Routing.CaddyClient` `:admin_socket`
  and `:platform_upstreams`, `FullstackImage` `:rebuild`,
  `ReencryptCredentials` `:previous_key`, and `:blueprint_secret_defaults`
  as resolved strings.
- Ask the platform, never `ExSandbox` or `AshSandbox`, in a product
  (`platform/FR-132`, `platform/FR-133`): `Lagrange.Hosting.container_runtime_available?/0`,
  `Lagrange.Hosting.allowlist_refusal_message/1`, `Lagrange.Hosting.rehearsal_placeholder/0`,
  `Lagrange.Hosting.Egress.parse/1`; name a stack's mechanism `:beam`, `:gateway`
  or `:docker` under `:sandbox_mechanisms` (`Lagrange.Hosting.Registry.resolve/1`).
  The sandbox settings arrive through the name table from `LAGRANGE_SANDBOX_*`
  and `LAGRANGE_BROWSER_ROOT`. The probe unit evaluates
  `Lagrange.Hosting.SandboxProbe.run/0`; a product ships no `probe_sandbox/0`.
  A host grader launches one sandbox with `SandboxProbe.probe/2` through
  `SandboxProbe.mechanism/0` and prints the verdict with `SandboxProbe.report/1`.
  `mix host.probe --capabilities` evaluates `SandboxProbe.run_capabilities/0`
  on the host as the serving account, which prints the capability table.
- Hosting resources are tenant-scoped through `Lagrange.Resource`. A
  cross-tenant sweep reads with `authorize?: false` through
  `Lagrange.Resource.PlatformRepo` and stays an idempotent system action.
- Adopting the package renames stored worker and outbox names. Copy
  `priv/templates/migrations/move_hosting_names.exs` into the product with the
  pin that adopts it, keep a shim per renamed worker for one release, then
  ship `move_the_old_node_hosting_names.exs` and delete the shims.
- Keep the old wire names readable: `.axonn-app.env`, `AXONN_*` variables,
  `axonn-slot=` markers and proxy tags are held by applications and hosts
  already running (`deployment/FR-121`), so the platform writes the new name
  beside the old.
- Build hosting rows in a test through `Lagrange.Hosting.Test.Generators`
  (`Generators.project/1`, `Generators.environment/1`,
  `Generators.artifact/1`, `Generators.deployment/1`), or name them:
  `@tag given: [deployment: :live]` (or `:building`, `:failed`; none leaves it
  `:admitted`) brings its tenant, scope, project and environment. An
  environment takes the registered stack; with none registered it installs
  the fake mechanism under `:elixir`.
- Stand in for a sandbox mechanism with `Lagrange.Hosting.Test.Mechanism`
  (`Mechanism.install/2`, or `@tag given: [:sandbox]` / `[sandbox: :failing]`)
  rather than a hand-written module: it is owner-scoped, so it runs
  `async: true`. Build the sandbox it is handed with `Mechanism.sandbox/1`;
  it answers `Mechanism.call/5` in the test's node. Read what it was handed with `Mechanism.calls/0`,
  `Mechanism.calls/1` and `Mechanism.last/1`; drive failures with
  `Mechanism.fail_next/2`, `Mechanism.heal/0` and `Mechanism.set_status/2`,
  and read state with `Mechanism.status_of/1` and `Mechanism.installed?/0`.
  Answer a sandbox command's output with `Mechanism.on_execute/1`.
- With `env: Mix.env()` on this dependency, a suite's hooks are
  `Lagrange.Hosting.Extension.suite/0`: `SandboxReaper.reap_stale!/1` before the
  run and `DatabaseSweeper.sweep/0` once its database is up (`testing/FR-922`).
- Read the edge's routing health with `Routing.CaddyReconciler.status/0`
  (`routing/FR-061`): the last pass and `failing_since`, or `:no_router` on a
  node without a reconciler. Ask for a pass with `CaddyReconciler.request/0`;
  never wait on one from a request.
- `db.provisioner` (`Lagrange.Hosting.Provisioner.run/0`) creates or
  reasserts the sandbox provisioning role as `LAGRANGE_DB_SUPERUSER`:
  `mix lagrange.op db.provisioner`, or `Lagrange.Platform.Release.op/2` in a release.
- A sleeping site's visitor is answered by `Lagrange.Hosting.Web.ColdStart`
  from the snapshot the idle sweep captured (`sandbox/FR-330`, `sandbox/FR-331`),
  and other waking requests are held up to `hold_ms` (`sandbox/FR-332`). Tune
  both under `config :lagrange_hosting, Lagrange.Hosting.Web.ColdStart`:
  `hold_ms:` (8000, env `LAGRANGE_COLD_START_HOLD_MS`) and
  `snapshot_max_bytes:` (5 MB, env `LAGRANGE_SNAPSHOT_MAX_BYTES`; `0` turns
  either off). Set `hold_ms: 0` in the product's test config, or every
  cold-start test waits the hold. The product generates the `page_snapshots`
  table with `mix ash.codegen`.

- Applications get mail and SMS through two items, `mail` and `sms` (`priv/items/`),
  installed per project like any integration. The `mail` item gives the
  application `SMTP_HOST`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`,
  `MAIL_FROM` and, when the owner has an address, `MAIL_REPLY_TO`. The application
  sends over SMTP to the platform gate (`Lagrange.Hosting.Mail`), which rewrites
  `From` to `<project>@<platform application domain>`, relays it, and records an
  outcome per message (`Lagrange.Hosting.Mail.Outcome`). The cap is the project
  setting `MAIL_MONTHLY_MESSAGES` (1,000 when unset); mail past it is held and
  released oldest first by `Lagrange.Hosting.Mail.Release`. Turn the gate on with
  the `Mail` config; a product names the sender with the optional
  `mail_sender/1` callback of the `Product` port.
- The `sms` item gives `SMS_URL` and `SMS_TOKEN`. The application posts `{to, text}`
  to `SMS_URL` (mounted at `/sms/v1`, `Lagrange.Hosting.Sms`) with the bearer
  token; the text is validated by the kernel's SMS direction and sent through the
  project's connection, or recorded only when none is connected. Set the host's
  address with `LAGRANGE_SMS_URL`.

## Wiping tenant work on a host

`Lagrange.Hosting.Wipe.main/1` runs the wipe on the serving node (`bin/<product> rpc
'Lagrange.Hosting.Wipe.main(yes: false)'` counts, `yes: true` removes) and prints a line
per kind and per failure (`hosting/FR-1960`). `Lagrange.Hosting.Wipe.run/1` is the same as
data, `Lagrange.Hosting.Wipe.kinds/0` lists the kinds in removal order and
`Lagrange.Hosting.Wipe.sweep/5` removes the items of one kind.

## The hosting kit's functions

The kit ships in the package's `test_kit/` directory, compiled only in `:test`
(`testing/FR-1567`).

- `Lagrange.Hosting.Test.Generators`: `Generators.running_sandbox/1,2` provisions and starts a
  sandbox for an environment and destroys it when the test exits, `Generators.slice/2` writes a
  sandbox slice with a memory limit and points the test's slice configuration at it, and
  `Generators.expire_release_retry/1` makes a holder's pending sandbox release due now. (check: kit_usage_rules)
