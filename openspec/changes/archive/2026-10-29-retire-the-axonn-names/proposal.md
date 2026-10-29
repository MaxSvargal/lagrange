## Why

`own-names-by-their-reader` set the rule (a name takes the prefix of the
code that owns or reads it) and moved the internal names, but about 3,800
lines under `packages/` and `ops/` still say `axonn`: ~545 `axonn_*` host
role variables, the `AXONN_*` pins in `services.env`, the host scripts'
`AXONN_*` variables, the test configs' `AXONN_TEST_*` reads, host-wide file
and unit names, and test fixtures. A second product reads another
product's name in its inventory, its pins and its host, and nothing stops
a new one from landing.

Depends on: `own-names-by-their-reader`.

## What Changes

- **Classify every remaining name by its reader:**
  - *Framework-owned* names (pins, framework env vars, host role
    variables) become `LAGRANGE_*` / `lagrange_*`.
  - *Product-owned* names (a unit, slice, account, path or health check
    per product) derive from `lagrange_product`: `<p>@.service`,
    `/run/<p>-deploy`, `<p>-backup`.
  - *Host-wide* files and units take `lagrange-*`. The role removes the old
    file and disables the old unit, as it did for `lagrange-drift.*`.
  - *Test fixtures and internal identifiers* take neutral names.
  - *Frozen contracts* keep their names, each with its reason in the
    allowlist. These are names that live data, deployed tenant apps or
    external systems read: the generated-app variables, persisted file and
    ref names, stored-design attributes, DNS labels, cookies, headers,
    migrations and snapshots.
- **Window until 2026-12-31.** Each old framework-owned name is still read
  when its new name is unset, and the reader prints one deprecation line
  naming the new key. Covered: the generated playbook maps `axonn_*`
  inventory variables, the host scripts read `AXONN_*`, the test kit and
  tooling read `AXONN_*`, and `services.env` readers accept the old keys.
- **One upgrade.** `mix lagrange.upgrade` rewrites a product's copy: its
  `services.env` keys, its `ops/ansible` variables, `ops/host/*.env`, the
  release-commit variable in `mix.exs`, and the Caddyfile's framework
  variables.
- **Templates and installers** generate no `axonn` name.
- **Gate.** The `old_names` source rule fails on any `axonn` in `packages/`
  or `ops/` outside archived changes, CHANGELOGs and the allowlist
  `ops/baselines/old_names.tsv` (glob, pattern, reason). It replaces the
  report-only `package_surface` old-name count and its ceilings.
- **BREAKING:** the renamed host role variables, pins and script variables
  (window until 2026-12-31), and the host-wide file names.

## Non-Goals

- Renaming the generated-app contract (`AXONN_AI_*`, `AXONN_DB_*`,
  `AXONN_SECRET_KEY_BASE`, `AXONN_PREVIEW_FRAME_ANCESTORS`).
- Migrating persisted names: migrations, resource snapshots, stored
  designs, git refs and the `.axonn/` workspace directory.
- Editing axonn or Reelsberry; they adopt with `mix lagrange.upgrade`.
- Changing the copyright holder in the packages' LICENSE files.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-099` (host names carry the framework's
  or the product's name, with a dated window for the old variables).
- `platform`: adds `platform/FR-080` (a pin bump rewrites a product's old
  framework names).
- `testing`: adds `testing/FR-309` (the framework tree names no old
  product).

## Impact

The `lagrange_host`, `lagrange_hosting` and `lagrange_browser` Ansible
trees, `lagrange_host/priv/bin/*` and its lib; `services.env` and its
readers (`LagrangeTestKit`, `ops/lib/starter.ex`, `mix services.outdated`);
the packages' `config/*.exs` test configs; `Lagrange.Product.Upgrade` and
`lagrange_kernel.upgrade`; the generator templates; `.gatehouse.exs` and
the packages' `old-names.ceiling`; `Ops.Gates.SourceRules`. Every package
CHANGELOG gets a `### Breaking` entry.

## Consumers

- axonn: `ops/ansible/inventory`, `services.env`, `ops/host/product.env`
  and `mix.exs` change on its next `mix lagrange.upgrade`. Its host keeps
  every product-derived name (`lagrange_product: axonn`).
- Reelsberry: the same files change in one upgrade.

Cost: one shim task in the generated playbook, one fallback per reader
world (shell, Elixir, Ansible), and a 120-row allowlist.
Escape hatch: an allowlist row names a deliberate leftover and its reason.
