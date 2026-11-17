# Upgrading

## One connection (`standardize-the-product-connection`)

A product connects with one config key per fact, one child, one runtime call and one
suite call. `mix lagrange.upgrade` runs `Lagrange.Product.Upgrade.Connection`, which does
each row below and prints a notice for what it cannot rewrite.

| Value | Now | The upgrade |
|---|---|---|
| Keys equal to a package's default | Left out | Removes them; a value of the product's own stays |
| `Lagrange.Platform.Application.boot!/0`, `children/3`, `oban_config/2`, `:start_platform?` | `{Lagrange.Platform, product: MyApp.Product}`, `Lagrange.Platform.oban_config/2` | Rewrites the `Application`; names an aliased or unusual call |
| Hand-built tree in `test/test_helper.exs` | `LagrangeTestKit.start_platform(product: MyApp.Product)` under `test: "test --no-start"` | Rewrites a helper starting only the platform; names one with work of its own |
| `pipelines:`, `event_sinks:`, `participants:`, `product_name:` in config | `engine do`, `tenancy do`, `identity do name` on the definition | Moves each, from every config file but `test.exs` and `runtime.exs` |
| `payments` under `identity` | `billing do payments(...)` | Moves it |
| `Lagrange.Extension.tenant_content/0` | The resources' `tenant_content` sections | None: an extension removes the callback |
| Reads of `System.get_env` for platform keys | `Lagrange.Product.Runtime.config(MyApp.Product, config_env())` | Adds the call to `runtime.exs`; your own reads stay |
| Role in `config/dev.exs` and `config/test.exs` | The name table's `<app>_app` | Removes the test row and prints the statement below |

Run `mix lagrange.db.roles`, then once per local database move the tables to the new role:

```sql
REASSIGN OWNED BY <old_role> TO <app>_app;
```

Without it the migrations fail on tables the old role owns. A suite's `:pipelines`,
`:event_sinks` and `:participants` keys stay, as what a suite puts in place of the
definition.

## The Axonn names leave what people see (`remove-the-axonn-name-from-what-people-see`)

A name a person or model reads now follows the product's declaration. A name an
operator or workspace reads is a neutral `lagrange` name. No code step runs: the
platform reads old and new side by side, and writes both where an old reader may
still run. Host and tooling names are read under their old form until 2026-12-31.

Four rows ask a product to act. The rest are listed so an operator can recognise
what moved.

### What a product must do

| Value | Do this | If you do not |
|---|---|---|
| `Lagrange.Billing.seed_plans/0` default file | Copy `priv/billing/plans.sample.yaml` into the product as `priv/billing/plans.yaml` and set `config :lagrange_billing, :plans_path, {:my_app, "priv/billing/plans.yaml"}` (or a path) | `seed_plans/0` returns an error naming the key and writes nothing |
| Generated `contract.md` regions | Run `mix openspec.ash.sync` at the pin bump and commit the result. | `mix openspec.ash.sync --check` reports them stale, because action descriptions no longer cite specs that stayed with a product. Nothing changes at run time. |
| `health_uri /_axonn/serving` in the product's Caddyfile | Done by `mix lagrange_web_kit.upgrade`, which `mix lagrange.upgrade` runs; every pin since 2026-11-02 answers `/_lagrange/serving`, so a rollback still answers | Keeps working until 2026-12-31, when the plug stops answering the old path |

| `lagrange_release_env_required` from `lagrange_hosting` | The hosting extension no longer requires `AXONN_SANDBOX_REAP_RECLAIM`, `AXONN_RUN_HISTORY_COMPACTION_ENABLED` or `AXONN_IDLE_STOP_ENABLED` in the release's env file, because no package reads them. A product whose own config reads them keeps them, and declares the check under `vars` in its own `roles.exs` to keep it. | The flags still work. Convergence just stops checking that the file sets them, so a new host without them runs without those sweeps. |

### Follows the declaration

`Lagrange.Config.product_slug/0` is `identity.name` lowercased, keeping letters
and digits. Axonn's slug is `axonn`, so its values do not
change. Renaming `identity.name` moves all of these, so treat it as a migration of
the host names.

| Value | Becomes | Old value |
|---|---|---|
| `fragment.language.md` "reads Axonn" | the declared product name | none |
| MCP server `axonn`, `mcp__axonn__*` | `<slug>`, `mcp__<slug>__*` | stored events with the old tool name still read as narration |
| DNS `_axonn-join`, `_axonn-challenge` | `_<slug>-join`, `_<slug>-challenge` | the verifier tries the new label, then the old; a published record needs no change |
| Cookies `_axonn_passkey`, `_axonn_known` | `_<slug>_passkey`, `_<slug>_known` | read both; no session is lost |
| cgroup `axonn/model_access` default | `<slug>/model_access` | delegated per product; set it in config to keep another |
| `axonn-sandbox.slice`, `axonn.slice` defaults | `<slug>-sandbox.slice`, `<slug>.slice` | set it in config to keep another |
| `/var/lib/axonn/drift.json` default | `/var/lib/<slug>/drift.json` | matches `lagrange_drift_summary` |
| `Axonn.Release.probe_sandbox()` in the probe unit | `Lagrange.Hosting.SandboxProbe.run()` | `<Product>.Release.probe_sandbox/0` is unused; delete it |

### Read second until 2026-12-31

Set the new name when you next touch the environment. Until then the old one works.
A read through `Lagrange.Env.renamed` logs one line naming the variable to set. The
reads in config files, `lagrange_ai` and the pool size take the old name silently.
The window ends when the rows marked `window` in `ops/baselines/old_names.tsv` are
deleted, with the old reads they cover. Lagrange's `old_names_window` gate fails on
any such row left after that date. No running product checks it.

| Old | New |
|---|---|
| `/_axonn/serving` | `/_lagrange/serving` |
| `AXONN_DB_SUPERUSER`, `AXONN_DB_SUPERPASS`, `AXONN_DB_AUTOSTART` | `LAGRANGE_DB_SUPERUSER`, `LAGRANGE_DB_SUPERPASS`, `LAGRANGE_DB_AUTOSTART` |
| `AXONN_DB_HOST`, `AXONN_DB_PORT`, `AXONN_TEST_DB_*` in tests and the starter | `LAGRANGE_DB_HOST`, `LAGRANGE_DB_PORT`, `LAGRANGE_TEST_DB_*` |
| `axonn-test-pg`, `axonn.test.*` container labels | `lagrange-test-pg`, `lagrange.test.*`; old containers are still reaped |
| `axonn-test-<pid>-*` buckets, `axonn-test-shares` | `lagrange-test-<pid>-*`, `lagrange-test-shares` |
| OpenSpec schemas `axonn`, `axonn-minimal` | `lagrange`, `lagrange-minimal`; the old names are symlinks, so `schema: axonn` keeps resolving |

### Read for as long as data holds them

A generated app holds these in its own source, an old commit or a stored row, so
they have no date. The platform writes the new name and keeps reading the old.
`platform/FR-080` still leaves a product's own copies of the generated-app
variables alone, and `mix lagrange_kernel.upgrade` does not rewrite them.

| Old | New | How the old one stays |
|---|---|---|
| `AXONN_DB_*`, `AXONN_SECRET_KEY_BASE` | `LAGRANGE_DB_*`, `LAGRANGE_SECRET_KEY_BASE` | both written |
| `AXONN_AI_TOKEN`, `AXONN_AI_GATEWAY` | `LAGRANGE_AI_TOKEN`, `LAGRANGE_AI_GATEWAY` | both written; `lagrange_ai` reads the new name |
| `AXONN_PREVIEW_FRAME_ANCESTORS` | `LAGRANGE_PREVIEW_FRAME_ANCESTORS` | both written; the generator emits the new name, an old app reads its own |
| `.axonn-db.env`, `.axonn-app.env` | `.lagrange-db.env`, `.lagrange-app.env` | both written; old sourced if new is absent |
| `refs/axonn/generated` | `refs/lagrange/generated` | old read as a fallback |
| `refs/axonn/attempts/*` | `refs/lagrange/attempts/*` | nothing reads a kept attempt; the old ref stays and keeps its commits |
| `.axonn/plan.json`, `.axonn/renders/`, `.axonn/scaffold.json` | `.lagrange/*` | read second, both excluded |
| `axonn.yaml` | `lagrange.yaml` | both read; an entry only the old file declares still counts |
| `axonn-slot=`, `axonn-app.log`, `.axonn-boot`, `.axonn-deps-*` | `lagrange-*` | a running server keeps its tag and log; a missing mark costs one check |
| `agents.axonn.local`, `platform@axonn.local` | `agents.<slug>.local`, `platform@<slug>.local` | history stays; the origin trailer is what is read |
| Stripe metadata `axonn_project` | `lagrange_project` | read both |
| Ameriabank holder prefix `axonn-` | `holder-` | a saved card's holder is stored per method, never recomputed |

### Moved without a read of the old value

| Old | New | Who is affected |
|---|---|---|
| `lagrange_site` robots agent `axonn-reference` | `config :lagrange_site, :robots_agent`, default `lagrange-reference` | a product that documents its crawler sets the config |
| `organization: "axonn"` Hex branch in the packages' `mix.exs` | none, a package takes its siblings by path | a product that resolves the packages from that Hex organization takes them from a checkout or git `subdir` |

### Rollback

An older pin boots, because every variable and both env files are written under old
and new names. It does not see what this pin wrote only under a new name:

| Written after the bump | On the older pin |
|---|---|
| `refs/lagrange/generated` | that workspace's next build starts a new line of history |
| `refs/lagrange/attempts/*` | stays in the repository, unread |
| `.lagrange/plan.json`, `.lagrange/scaffold.json`, `.lagrange/renders/` | not read, so the plan is made again |
| `lagrange.yaml` | not read, so the project keeps what it had |
| `_<slug>-*` DNS labels and `_<slug>_*` cookies, for a slug other than `axonn` | a hostname proves itself again and a visitor signs in again |

### What stays

`ops/baselines/old_names.tsv` lists every remaining line and why. The kit's `axonn:*`
browser events and `x-axonn-*` headers are now `lagrange:*` and `x-lagrange-*`, and
`mix lagrange_web_kit.upgrade` rewrites a product's uses of them. The canvas fold's
`data-*` marks take `config :lagrange_canvas, attribute_prefix:`, `data-lagrange` by
default: a product whose stored designs carry `data-axonn-*` sets `"data-axonn"`.
