## Why

Lagrange still names what it owns after its first product. 159 distinct
`AXONN_*` variables, 197 `axonn_*` host-role defaults, about 40 `axonn-*`
host files, `axonn.*` OTel span names, the `axonn_test_roles` advisory lock
and the `axonn_tpl_` template prefix all live in framework code. A second
product on the same host collides on the database role, OS user, units,
slice, env file, slot ports and Erlang node names, and a second product's
operator reads another product's name in every tool.

Depends on: `check-the-product-at-boot`, `read-config-not-os-env`.

## What Changes

- **Rule.** A name takes the prefix of the code that owns or reads it:
  - *Internal identifiers* are fixed `lagrange.*` / `LAGRANGE_*`:
    telemetry events, OTel span and attribute names, advisory locks, queue
    names, template prefixes, and env vars read by tooling and tests
    (`LAGRANGE_TEST_*`, `LAGRANGE_PREPUSH`, host scripts). Product identity
    in traces is the `service.name` resource attribute.
  - *Product identity a person sees* comes from the product declaration
    (`check-the-product-at-boot`).
  - *Host resources* are named per product from one `lagrange_product`
    variable: DB `<p>_prod`, role `<p>_app`, OS user, `/opt|/etc|/var/lib|/srv/<p>`,
    units, slice, env file, Erlang node names.
  - *Host-wide resources* (alerting, backups, firewall, base, confinement,
    drift, escrow) take `lagrange_*` / `lagrange-*`.
  - *Generated-app contract* (`AXONN_AI_*`, `AXONN_DB_*` in generated
    `runtime.exs`, `AXONN_SECRET_KEY_BASE`, `AXONN_PREVIEW_FRAME_ANCESTORS`,
    `AXONN_AI_TEST_LIMIT`) is frozen: deployed tenant apps read it.
- **Window.** A renamed variable is read `LAGRANGE_X || AXONN_X` for one
  pin; code that sets one (`LagrangeTestKit.Database.mix_build/3`,
  `LagrangeHost.converge/1`, the env templates) sets both.
- **Multi-app host** is `host-several-products-on-one-host`, which builds on
  these names.
- **BREAKING** for observability queries: `axonn.*` span and attribute
  names become `lagrange.*` in one release.

## Non-Goals

- Migrating the production host: with `lagrange_product: axonn` every
  derived product name equals today's (`axonn_app`, `axonn_prod`,
  `/etc/axonn`, `/var/lib/axonn`, `axonn.slice`).
- Renaming the generated-app contract.
- Provisioning a second product; only the derivation and checks ship.
- Making internal names configurable.
- Renaming the "studio" product word in framework code (follow-up in design.md).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-093` (host resources are named per product).
- `observability`: adds `observability/FR-011` (internal telemetry names are the framework's).
- `testing`: adds `testing/FR-292` (renamed tooling variables have a one-pin window).

## Impact

`packages/lagrange_host` (roles `platform`, `alerting`, `backups`,
`firewall`, `base`, `confinement`, `drift`, `escrow`, `gateway`; `priv/bin/*`;
`lib/lagrange_host.ex`), `packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex`,
`ops/lib/lanes.ex`, the engine's tracing and span sites
(`executor.ex`, `manifest.ex`, `roles/model.ex`, `walls.ex`,
`stage_worker.ex`, `tracing.ex`, `tracing/egress.ex`), the starter
template's `test.exs.eex`, every package CHANGELOG under `### Breaking` for
the span names. axonn's side: `adopt-the-framework-names-and-config-keys`.

## Consumers

- axonn: `ops/host.exs` (`release: "axonn"`) and `ops/ansible/inventory/group_vars/all/slots.yml` drive the host today.
- Reelsberry: a second product that cannot share axonn's host until its names derive from its own.

Cost: one `lagrange_product` variable and derived defaults; one fallback read per renamed variable for one pin.
Escape hatch: an inventory overrides any derived default.
