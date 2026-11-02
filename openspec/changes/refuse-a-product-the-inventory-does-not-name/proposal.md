## Why

A converge with one product's inventory on a host that also serves another product replaces the shared files and stops the other product. Run against a live Axonn in the systemd rehearsal container, Reelsberry's inventory replaced `/etc/caddy/Caddyfile`, `/etc/garage.toml`, `/etc/nftables.conf` and `/etc/pgbackrest/pgbackrest.conf`, stopped Caddy, and on the next converge `removed.yml` stopped `axonn@a` and `axonn@b`. Nothing in the inventory said to do that. The host's marker was the only input.

The same run found that an inventory without `lagrange_product` stops at the firewall under ansible-core 2.18.6. The role default comes from a lookup, and a conditional that embeds `{{ lagrange_product }}` is refused as unsafe. That failure hides the first defect, so the two go together.

## What Changes

- A converge reads the host's production markers before any change and stops, naming the product, when a marker's product is neither listed nor named in the new `lagrange_products_removed`.
- `removed.yml` stops only products named in `lagrange_products_removed`. Dropping a product from `lagrange_products` no longer retires it by itself.
- The firewall and WireGuard conditionals stop embedding a template.

## Impact

A product retiring a neighbour adds one inventory line. Every product regenerates `ops/ansible/site.yml` at its next pin. This change does not make two repositories able to share a host.
