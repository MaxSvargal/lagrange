## Why

A product that deploys with the framework still writes host files the framework could own, and the second product copies them. Reelsberry's inventory, `requirements.yml` and env template are copies of Axonn's. Each copy drifts on its own, and a framework change that needs a host-side grant or setting has nowhere to put it except the product.

The sharpest case is the probe grant. `release.sh` starts `<product>-probe@<slot>.service` through `sudo -n systemctl` when lagrange_hosting installs the probe unit, but `accounts/templates/cutover.sudoers.j2` does not grant that start. Only Axonn's hand-written `ci/templates/axonn-deploy.j2` does, by copying the whole cutover grant list and adding two lines. A product that deploys with the framework's grant alone cannot probe a sandbox before a switch.

Owner decision on the grant (2026-11-09, chat, verbatim): "Yes, be rootless if possible and necessary, anyway platform must handle this." The platform renders the grant from what an extension declares, and nothing in a product copies it.

## What Changes

- **An extension declares the cutover unit operations it needs** (`deployment/FR-277`). A roles manifest names `cutover: ["start %{product}-probe@%{slot}.service"]`. `cutover.sudoers.j2` renders those lines, with the product and each slot filled in. lagrange_hosting declares the probe start, and nothing broader. An entry whose verb is not a unit operation, or whose unit does not start with the product's name, is refused when the manifests are read.
- **The host inventory has framework defaults** (`deployment/FR-278`). The budget fractions, the toolchain paths, the default slot table, `lagrange_memtotal_mb`, `lagrange_pg_version_default`, `lagrange_wireguard_enabled` and `lagrange_restart_services` become role defaults derived from `lagrange_product`. Hosting's `gateway` role defaults `lagrange_accounts.gateway` to `<product>-gw`. `LagrangeHost.ansible_core/2` falls back to the package's `tools.pin` when the product has none.
- **Each extension contributes its release-env lines** (`deployment/FR-279`). A roles manifest names `release_env: "env/<name>.env.j2"`. `release.env.j2` renders the kernel's fragment, then each registered extension's, then the product's template, which becomes optional.
- **A manifest declares the gateway and CI plays** (`deployment/FR-280`). `gateway:` names the roles a gateway host and the platform host's link take, as `loop:` does for a loop host. `ci:` is opt-in and names the CI host's roles. lagrange_host ships a `ci` role that reuses `accounts` and the `databases` CI cluster.
- **`mix host.lint`** (`deployment/FR-281`) runs ansible-lint over the product's and every registered package's roles. It uses the same roles path and collections the converge uses.
- **The framework ships a dev-services compose** (`deployment/FR-282`). `mix lagrange.services.up` starts Postgres and Garage on the ports and images `services.env` pins. A product needs no compose file of its own.
- **`.env.example` is generated from the name table** (`deployment/FR-283`). `mix host.env.example` writes every variable the registered extensions' `config_keys` declare, marking the required ones.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: declared cutover unit operations, inventory defaults, release-env fragments, gateway and CI plays, a lint task, dev services, a generated env example.

## Impact

- `lagrange_host`:
  - `LagrangeHost.Playbook` reads `cutover:`, `release_env:`, `gateway:` and `ci:`.
  - `accounts/templates/cutover.sudoers.j2` changes.
  - `platform/templates/release.env.j2` changes.
  - Role defaults are added in `accounts`, `platform`, `databases`, `toolchain` and `base`.
  - A new `ci` role ships.
  - `LagrangeHost.ansible_core/2` gains the pin fallback.
  - New tasks: `mix host.lint` and `mix host.env.example`.
- `lagrange_hosting`:
  - `roles.exs` gains `cutover:`, `release_env:` and `gateway:`.
  - `gateway/defaults/main.yml` names the gateway account.
  - `builder_platform/templates/product-probe@.service.j2` is unchanged (design D2).
- `lagrange_kernel`: `priv/services/compose.yml` and `mix lagrange.services.up`; the kernel's release-env fragment.
- `lagrange_storage`: its release-env fragment.
- Products, once they take the pin:
  - Axonn deletes `ci/templates/axonn-deploy.j2`, `gateway.yml`, `ci.yml`, `requirements.yml` and `ansible.cfg`, and most of `inventory/group_vars/all/{budget,main,slots,toolchain}.yml`.
  - Axonn shrinks `templates/axonn.env.j2` to its own lines, and drops `docker/compose.dev.yml`, `compose.platform.yml` and `axonn.env.example`.
  - Reelsberry deletes its copies.
  - Axonn's Caddyfile keeps only global options. The hosting and storage parts already render every site block it defines (audit A1); that cleanup is the product's and needs no part option.

## Non-Goals

- Moving `release.sh`'s `probe_sandbox` out of lagrange_host. It names the probe unit by convention, which is FR-276's concern, not the grant's.
- Defaults for the rest of a product's `product.yml` (generated secrets, escrow lists). Those differ per product today and get their own change once a second product shows the shared part.
- A part option for the edge. No site block of Axonn's needs one.

## Consumers

- `packages/lagrange_host/priv/bin/release.sh` (`probe_sandbox`) already starts the probe unit. With FR-277 the framework's grant covers it, and Axonn's `axonn-deploy.j2` goes.
- Reelsberry deploys through the same toolkit, and today copies Axonn's inventory, `requirements.yml` and env template.

Cost: four manifest keys read by one module, two Jinja templates, role defaults, one new role, two mix tasks and a compose file.
Escape hatch: a product's inventory still overrides any role default, and its own release-env template still renders last. A product with no `ci:` gets no CI play.
