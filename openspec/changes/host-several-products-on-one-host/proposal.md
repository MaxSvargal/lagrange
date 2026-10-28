## Why

One host runs one product. The constraints are:

- slots live in the product's inventory (axonn `slots.yml`: a 4000/4370,
  b 4100/4470);
- `nftables.conf.j2` lists one product's dist ports;
- the Caddyfile, backups, alerts and the production-host marker each
  assume one product.

`own-names-by-their-reader` gives each product its own host names. This
change lets two products share a host.

Depends on: `own-names-by-their-reader`, `split-host-roles-by-extension`.

## What Changes

- **Shared roles run once per host:** base, firewall, Caddy, the Postgres
  cluster and wireguard.
- **Per-product roles run once per product, keyed by `lagrange_product`:**
  - user, units and slice;
  - env file;
  - database and role;
  - backups, alerts and marker.
- **Port bases are per product**, and the firewall takes the union of the
  dist ports. A converge refuses an inventory where two products overlap.
- **The shared Caddyfile imports `/etc/caddy/sites/<p>.caddy`.**
- **Backups and the restore drill run over every product's database.**
  Alerts name the product.
- **Host marker.** `/etc/lagrange/production-host` is read beside the
  per-product marker.

## Non-Goals

- Moving axonn's production host to a shared layout. With one product,
  the shared layout equals today's.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-074`. One host serves several
  products.

## Impact

The `lagrange_host` roles and inventory layout.

## Consumers

- axonn: production, unchanged with one product.
- Reelsberry: the second product (`deploy-to-a-host`).

Cost: inventory per product. Escape hatch: one host per product, as
today.
