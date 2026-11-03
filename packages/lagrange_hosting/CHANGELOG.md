# Changelog

## Unreleased

- The platform answers what a product asked a sandbox library (`platform/FR-107`): `Lagrange.Hosting.container_runtime_available?/0`, `allowlist_refusal_message/1`, `rehearsal_placeholder/0`, the `sandbox_status` type, `Lagrange.Hosting.Egress.parse/1` and `Lagrange.Hosting.Registry.resolve/1`, so `:sandbox_mechanisms` names a stack's mechanism `:beam`, `:gateway` or `:docker`. The extension's rows carry `LAGRANGE_SANDBOX_MECHANISMS`, `LAGRANGE_SANDBOX_GATEWAY_SOCKET`, `LAGRANGE_SANDBOX_TOOLCHAIN`, `LAGRANGE_SANDBOX_PREWARM` and `LAGRANGE_BROWSER_ROOT` (`Lagrange.Hosting.SandboxSettings`); a product drops its `config :ex_sandbox` lines. The `XDG_RUNTIME_DIR` fallback for the gateway socket is gone: the host playbook writes the variable.
- `Lagrange.Hosting.SandboxProbe` is the sandbox launch probe (`deployment/FR-218`), and `builder_platform`'s probe unit evaluates `Lagrange.Hosting.SandboxProbe.run()`. `<Product>.Release.probe_sandbox/0` is deprecated: nothing calls it once the playbook is regenerated, and a product deletes it at its next pin.
- `Lagrange.Hosting.SandboxProbe.run_capabilities/0` is the host capability report (`deployment/FR-219/S2`) that `mix host.probe --capabilities` prints; a product's `ops/host/probe.sh` is unneeded and goes at its next pin.
- `Lagrange.Hosting.Test.Mechanism.sandbox/1` builds the sandbox a test hands the double, which answers `call/5` in the test's node (`testing/FR-938`).
- ex_sandbox moves to `85ac91c`. The gateway closes the descriptor of every socket it adopts with `{:fd, fd}`, and its accept loops back off on `:emfile` instead of exiting. The gateway at `d7776fe` leaked one descriptor per forward and refused every forward once it reached its limit.
- The `registry` role is gone. Its Caddy snippet had no import since the private-registry releases retired, and nothing read the package or its key. A product drops it from `site.yml` at `mix lagrange.host.playbook`; a host keeps the inert files until an operator removes them (`deployment/FR-196`).
- The hosting extension's rows carry `former:`, and its `AXONN_` window rows are named owners of the old names (`deployment/FR-099`).
- Under `Mix.env() == :test`, `Lagrange.Hosting.Extension.suite/0` names `Lagrange.Hosting.Suite.SandboxReaper` and `Lagrange.Hosting.Suite.DatabaseSweeper` (`testing/FR-922`). Each removes only what an exited run of the same worktree marked (`Lagrange.Hosting.Suite.RunMark`); `reap_stale!/1` drops `:older_than_seconds`, `:storage_root` and `:exists?`.
- `DataStore.create/2` emits `[:lagrange, :hosting, :data_store, :creating]` before it asks the server for a database.
- A generated app gets `LAGRANGE_DB_*`, `LAGRANGE_AI_*`, `LAGRANGE_SECRET_KEY_BASE`, `.lagrange-*.env`, `lagrange.yaml` and `lagrange-slot=`; the old names are written or read beside them (`deployment/FR-121`).
- `FullstackImage.image/0` names the image `<product_slug>-sandbox-fullstack`.
- The manifest publishes `lagrange_pgb_socket_dir`, `lagrange_pgb_port` and
  `lagrange_provisioner_role`, which a product's release environment template
  reads from outside `sandbox_databases`' private scope; run
  `mix lagrange.host.playbook` to take them.
- `sandbox_prewarm` reads `mix.exs` and `mix.lock` on the controller, at
  `lagrange_prewarm_source`, in place of `lagrange_prewarm_sources` on the host,
  and `prewarm-build.sh` takes them as `MIX_EXS_BASE64` and `MIX_LOCK_BASE64`.
  The stamp keeps its format, so a current set is not rebuilt. A gateway no
  longer stages the inputs; `lagrange_gateway_prewarm.staging` is unused.
- The sandbox slice defaults to `<product>-sandbox.slice`, and the slice's
  local path follows the configured name; `:slice` and `:path` still override.

- `builder_platform`'s probe unit names the product from `lagrange_product` and
  `lagrange_release_module`, and `builder_storage` calls `lagrange-as`. A
  product on this role needs `<Product>.Release.probe_sandbox/0`.
- `Lagrange.Hosting.ApplicationEnv.install/2` writes
  `LAGRANGE_PREVIEW_FRAME_ANCESTORS` and `AXONN_PREVIEW_FRAME_ANCESTORS` from the new
  `Routing.Origin.studio_origins/0`, so the studio can still frame a generated
  app whose own default is now `'self'`.
- Hosting's tests run the engine's fixture product: its test config names
  `Lagrange.Engine.Test.FixtureProduct.Pipelines` and the platform's engine
  ports, so `given: [:run]` works in a hosting test (`testing/FR-312`).
- `Lagrange.Hosting.Test.Mechanism` ships in `lib/` (test env only): an
  owner-scoped sandbox mechanism double, `:healthy`, `:failing` or
  `:healing`, installed with `install/2` or `given: [:sandbox]`; an
  environment generated with no registered stack installs it
  (`testing/FR-311`).
- `Lagrange.Hosting.Test.Generators` ships in `lib/` (test env only):
  `project/1`, `environment/1`, `artifact/1` and `deployment/1`, and the
  `given:` names `:project`, `:environment` and `:deployment` (`testing/FR-310`).
- Hosting reads the kernel keys it uses, `token_signing_secret`, `product`
  and `Lagrange.Platform`'s `pubsub`, under `config :lagrange_kernel`; the
  `:lagrange_platform` ones are read until 2026-12-31 (`platform/FR-068`).
- `mix igniter.install lagrange_hosting` registers `Lagrange.Hosting.Extension`
  in the product; name the product's port in its `options:`
  (`platform/FR-074`).
- `lagrange_browser` is named with `env: Mix.env()` like its sibling path
  deps, so a product naming it the same way resolves without a conflict.
- Host roles move here from `lagrange_host` and axonn (`deployment/FR-095`):
  `gateway`, `builder_storage`, `sandbox_prewarm`, `builder_platform`,
  `registry`, and the sandbox parts of `confinement` (`sandbox_confinement`)
  and `databases` (`sandbox_databases`). They run when the product registers
  `Lagrange.Hosting.Extension`; the `gateway` Molecule scenario moves with
  them.

### Breaking

- `Lagrange.Hosting.Extension.suite/0` exists only under `Mix.env() == :test`.
- `Lagrange.Hosting.ApplicationSecret.platform_prefix/0` becomes `platform_prefix/1`, which answers which of the platform's prefixes a name begins with, or `nil`, since a stored name may begin with `LAGRANGE_` or the old one.

## 0.1.0

- The package: hosting moves out of axonn as `Lagrange.Hosting.*`, registered
  through `Lagrange.Hosting.Extension` with a `Lagrange.Hosting.Product` port
  (`platform/FR-034`).
- Configuration moves from `config :axonn` to `config :lagrange_hosting`, and
  telemetry events from `[:axonn, ...]` to `[:lagrange, ...]`.
- Migration templates rename the stored job and outbox names.
