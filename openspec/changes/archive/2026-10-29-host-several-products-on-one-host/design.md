## Decisions

- **The inventory lists products.** `lagrange_products: [...]` with
  per-product vars. One product means today's layout.
- **Shared Postgres cluster, one database and role per product.** It
  reuses the per-product names from `own-names-by-their-reader`. Each
  role owns only its database and has no `CONNECT` on the others; `public`
  has `CONNECT` revoked on every product database.
- **Deploy locks are per product.** `deploy-lock.sh` takes
  `/run/<p>/deploy.lock`, so two products deploy at once and one product
  deploys once at a time.
- **Removing a product stops it and keeps its data.** Dropping a database
  on an inventory edit would lose a customer's data; an operator drops it
  by hand.

## Reuse record

- Caddy `import` for site files.
- The `own-names-by-their-reader` derivations.
- The molecule backups scenario, extended to two products.

## Enforcement

Molecule scenarios keyed `deployment/FR-094/S1` to `S7`.

## Risks / Trade-offs

- **Noisy neighbours.** Mitigation: each product keeps its own slice and
  memory limits.
