## Why

Connecting a product to Lagrange takes too much product code, and no two
products do it the same way. Reelsberry sets about 55 framework keys across its
config files. Axonn sets 192. The starter itself writes about 25 engine
and kernel defaults into every new product, although `platform/FR-079` says
package defaults live in the package. A product's test helper builds Oban,
PubSub and the engine supervisor by hand and names modules from three packages.

The names are not standard either. The starter documents the role `<app>_app`,
but nothing in a product's test run creates it. The template's roles come from
building `lagrange_kernel` under its own `TestRepo`, which hardcodes `axonn_app`
and `axonn_test`, and `ops/lib/starter.ex` sets `LAGRANGE_TEST_DB_USER` to
`axonn_app` to pass. Reelsberry tried `reelsberry_app` and failed with
`invalid_password`. The same setting is `REELSBERRY_BASE_URL` in one product and
`IDENTITY_BASE_URL` in the starter. Hosting writes `LAGRANGE_DB_HOST` and
`AXONN_DB_HOST` side by side.

The upgrade path hides the drift. `mix lagrange.upgrade` warned that it had kept
`lagrange.exs` in Reelsberry and exited 0.

The review of the public interface says evolve, not rewrite. The product DSL, the
wiring findings, the generated playbook and the upgrader are sound and stay. Stating
the wider public surface is `state-the-public-surface`, and moving the two products
is `port-the-products-to-the-standard-connection`. Both build on this change.

Depends on: `remove-the-axonn-name-from-what-people-see`. Its tasks are done and it
archives first, because its `LAGRANGE_DB_*` names and accepted-old-value windows are
what this change's table starts from. `bound-the-platforms-hot-paths` is open and
touches the engine's sweeps and metering, so whichever lands second rebases its
`meter.ex` and sweep edits.

## What Changes

- **One name table.** One table derives a product's role, test database and
  service variables from its app name. Starter, test kit, hosting and doctor
  all read it. **BREAKING** for a product that sets another role or database
  name without saying so.
- **The test template uses the product's role.** The template builds its roles
  from the product's repo config. `axonn_app` leaves `TestRepo` and
  `ops/lib/starter.ex`. **BREAKING** for a local dev database owned by
  `axonn_app`.
- **One variable for each platform setting.** A setting is `LAGRANGE_*`, unless
  the ecosystem already names it (`PORT`, `DATABASE_URL`, `SECRET_KEY_BASE`, a
  provider's API key). Extensions contribute their own rows, so Hosting's settings
  exist only in a product that registers Hosting. `AXONN_*` reads leave the
  packages, apart from the persisted generated-app contract, which stays inside
  `lagrange_hosting`. **BREAKING** for hosts and shells that set the old names.
- **The tenant cluster gets its own name.** On Axonn's production host `AXONN_DB_*`
  is the tenant cluster that generated apps use, not the platform's database. It
  moves to `LAGRANGE_TENANT_DB_*` and never merges with `LAGRANGE_DB_*`. **BREAKING**
  for Axonn's host.
- **Defaults live in the packages.** A package answers each default key in its
  own code. Domains come from the extensions a product declares. A product's
  config holds product facts. The upgrader removes keys equal to the default.
  **BREAKING** for a product relying on a key the upgrader stops writing.
- **One start entry.** A product supervises `{Lagrange.Platform, product: ...}`.
  It replaces `Lagrange.Platform.Application.boot!/0` and `children/3` and the
  `start_platform?` flag. `oban_config/2` moves to `Lagrange.Platform` as a public
  read. **BREAKING**.
- **One runtime entry.** `runtime.exs` takes the platform's settings from one
  call that reads the name table.
- **One test entry.** `LagrangeTestKit.start_platform/1` starts what a product's
  suite needs, fakes included. Hand-built trees and suite wiring keys leave the
  test helper. A product's `test` alias passes `--no-start`, so the database
  exists before the tree starts. **BREAKING** for a suite that relies on the
  application starting before its helper.
- **The suite's safety nets ship with the platform.** The network guard and the
  watchdog move from Axonn into the test kit and are on by default. The sandbox
  reaper and database sweeper move into `lagrange_hosting`, and only a product
  that registers Hosting runs them. **BREAKING** for a Reelsberry test that reaches
  an outside host untagged.
- **The product definition declares more.** Pipelines, event sinks, participants and
  the payment provider move from config keys to DSL sections, and `product_name` goes,
  since `identity.name` holds the same fact. **BREAKING**, with an upgrader.
- **The connection is gated.** A ceiling counts the framework keys in a product's
  config and only goes down. An upgrader warning fails `mix lagrange.upgrade`.
- **Inline contexts.** `graph: [contexts: [...]]` takes a list, so a small
  product needs no `contexts.exs`. A path stays valid.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: the name table, package defaults, the start and runtime entries,
  the product definition, the connection ceiling and inline contexts. `FR-079`
  changes because the upgrader no longer copies keys into a product.
- `testing`: the test entry, the test template's role and the suite's safety nets.
- `deployment`: the variable names and where the old names may remain.

## Impact

- `lagrange_kernel`: `platform_application.ex`, `platform_release_template.ex`,
  `Lagrange.Product.Wiring`, `Lagrange.Product.Installer`, `lagrange_kernel.upgrade`,
  the starter templates, `README.md`, `usage-rules/extensions.md`, `UPGRADING.md`.
- `lagrange_resource`: `Lagrange.Extension` gains a variable on `config_keys/0` and
  a `suite/0` callback.
- `lagrange_gen`: `mix lagrange.upgrade`'s exit status.
- `lagrange_test_kit`: the new entry, the guard, the watchdog and `database.ex`
  (role locks, old labels).
- `lagrange_kernel`, `lagrange_engine`, `lagrange_resource`, `lagrange_storage`:
  default keys and their 14 `compile_env` reads. `lagrange_web_kit`,
  `lagrange_hosting`, `lagrange_model_access`, `lagrange_app` and
  `lagrange_admin_kit` hold 29 more, sorted by the same rule.
- `lagrange_hosting`: inventory variable names, the sandbox reaper and sweeper.
- `lagrange_host`: the playbook takes the name table's rows as data.
- `gatehouse`: inline contexts and the connection ceiling.
- `ops/lib/starter.ex` and the `old_names.tsv` rows this retires.
- No product. Each moves through its pin in `port-the-products-to-the-standard-connection`.

## Non-Goals

- Rewriting the product DSL or splitting packages.
- Publishing packages to Hex or a private registry. D8 runs a spike and records
  a verdict. Adoption is a change of its own.
- Renaming the persisted generated-app contract or data already stored under an
  old name.
- Renaming fixtures inside a package's own test suite, where nothing outside the
  suite reads them.
- Tier tags, the surface listing and Axonn's internal framework references, which are
  `state-the-public-surface`.
- Applying this to Reelsberry and Axonn, which is `port-the-products-to-the-standard-connection`.
- Renaming Axonn's own settings. `AXONN_*` stays right for what only Axonn reads.
- Moving Axonn's or Lagrange's large `ops/contexts.exs` inline. A path stays valid.
- Moving the test code compiled under `Mix.env()` out of package `lib` directories,
  sharing the `ops/lib` files Axonn and Lagrange both hold, and changing what the
  canary reports. Each is a change of its own.

## Consumers

- `apps/reelsberry/lib/reelsberry/application.ex` and `config/test.exs` in Reelsberry.
  Cost: Reelsberry's framework keys fall from about 55 to the ceiling in D3, and its test helper shrinks to one call. Its dev database moves to the role `reelsberry_app`. It gains a guard and a watchdog it never ran under, so a test that reaches an outside host now fails until it is stubbed or tagged.
  Escape hatch: a product may still set any default key itself or pass an option to the child, and the ceiling file records it.
- `apps/axonn/lib/axonn/application.ex` and `config/runtime.exs` in Axonn.
  Cost: its pin moves 12 commits or more, its 192 framework keys fall to product facts, its 95 runtime variables get sorted against the table, and its production host renames variables over one deploy. Its four test hooks leave its tree. Its roles and databases keep their names, because `axonn_app` and `axonn_test` are what the table derives.
  Escape hatch: a host keeps the old variable written for one deploy, the generated-app contract stays as it is, a key that must stay gets a recorded reason, and a suite may pass its own hook or `false` for any of the four.
