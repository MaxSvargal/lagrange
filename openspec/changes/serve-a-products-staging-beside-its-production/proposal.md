## Why

A product needs two instances: a stable production (for Axonn `axonn.io`, tenant apps under `*.axonn.io`) and a staging that follows the base (for example `axonn-stage.io` or `stage.axonn.io`, tenant apps under it). People review staging, and production gets exactly what staging ran. Today one product is one tenant row on a machine: the deploy keys every path on the product name, a product with the `lagrange_hosting` edge part may hold only one row per machine, and nothing moves a tested release from one instance to another without a rebuild. One machine serves both now, and staging moves to its own machine later.

## What Changes

- **An instance is an allocation row** (`deployment/FR-334`). A tenant row names the release it runs (`release:`) and its `environment:` (`production`, `staging`), so two rows `axonn` and `axonnstage` run the one `axonn` release with their own accounts, paths, database, secrets, ports, slice and route namespace. Moving staging to another machine is moving its row: data and config, no code.
- **The hosting edge serves one base domain per row** (`deployment/FR-335`). The on-demand TLS site covers the row's own base domain and its subdomains; the true catch-all for custom domains is held by at most one row on a machine; the machine's one ask listener hands each name to the row whose base domain holds it. Domains stay row config.
- **Nested domains warn, cookies stay host-only** (`deployment/FR-336`). A row whose domains sit under another row's base domain on the same machine converges with a warning naming cookie tossing and shared reputation. The framework's session cookies carry the `__Host-` prefix and never a `Domain` attribute.
- **A deploy targets an instance** (`deployment/FR-337`). `mix host.deploy --instance axonnstage` builds and cuts over that row only; without `--instance` it deploys the row named like the product, as today.
- **Promotion ships the digest staging ran** (`deployment/FR-338`). `mix host.promote --from axonnstage --to axonn` activates in production the release whose content digest staging serves, without a rebuild, through the existing blue/green cutover and rollback. Promoting into a `production` row is a person's act.
- **Staging yields to production** (`deployment/FR-339`). A non-production row's release slice gets a lower CPU and IO weight and a memory ceiling, so staging load never starves production on a shared machine.
- **Every instance says which it is** (`deployment/FR-340`). The row's environment reaches the release; logs, telemetry and alerts carry it; a non-production edge answers `noindex` and may require basic auth.
- **Staging has no real side effects** (`deployment/FR-341`). A non-production instance refuses a live payment key at its boot check, sends mail to a sink, and restores only its own backups, so production data never reaches it.
- **Sibling labels are reserved** (`routing/FR-062`). A label another row on the same base domain occupies (`stage` under `axonn.io`) joins the reserved set for tenant apps: the allocator walks past it and an explicit choice of it is refused with a message naming the instance.
- **The loop deploys to an instance** (`coding-loop/FR-308`). `staging: [host:, instance:]` in a product's loop config deploys the stable base to that row.

## Non-Goals

- Production deploys from the loop. Promotion is a person's command; the loop deploys staging only (`coding-loop/FR-045`).
- Copying, masking or sampling production data into staging. Staging seeds its own data.
- A second build pipeline or a promotion registry: the release directory and its content digest are the artifact.
- Choosing Axonn's staging domain. The layout recommendation is in design D3; the domain is row config.
- Pinning Lagrange itself to a stable tag (`pin-products-to-a-stable-release-tag`): that is the framework version a product builds with, not the release it ships.
- Per-loop machine shares (`budget-each-loops-machine-share`) and the owner's prepush priority (`give-the-main-proof-priority-on-a-loop-host`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-334` to `deployment/FR-341`.
- `hosting-routing`: adds `routing/FR-062`.
- `coding-loop`: adds `coding-loop/FR-308`.

## Impact

- `packages/lagrange_host`: `LagrangeHost.Allocation` (row `release` and `environment`), `LagrangeHost.Edge` (catch-all per row, nested-domain warning, release namespace check), `priv/bin/deploy.sh` and `mix host.deploy` (`--instance`), a new `mix host.promote`, `priv/bin/release.sh` (activate a release staged by another instance), `confinement` slice drop-ins, `platform/templates/caddy.env.j2` and the release env.
- `packages/lagrange_hosting`: `priv/ansible/edge/sandboxes.caddy.j2` and `sandboxes.env.j2`, `roles.exs` edge part, `Lagrange.Hosting.Routing.CaddyClient.prefix/0`, `Lagrange.Hosting.Routing.Changes.NormalizeHostname` reserved labels.
- `packages/lagrange_kernel`: the mailer boot check, an environment label in logger metadata and telemetry.
- `packages/lagrange_payments`: the live-key boot check for a non-production instance.
- `packages/lagrange_admin_kit`: the admin session cookie name.
- `packages/lagrange_loop`: `staging: [instance:]`.
- Axonn's host repository: a second tenant row and DNS for the staging domain.

## Consumers

- Axonn: `ops/host.exs` and its host repository's `lagrange_tenants` row `axonn` serve production today; the `axonnstage` row adds staging beside it.
- Reelsberry and RESHER: the same two rows once each runs a staging; RESHER's loop deploys its stable base through `staging: [instance:]`.

Cost: two optional row keys, one deploy switch, one mix task, one slice drop-in, one release env variable, four boot or converge checks, one reserved-label source.
Escape hatch: a product with one row and no `release:` or `environment:` converges and deploys exactly as before; a product may still put staging on a machine of its own with its own host repository.
