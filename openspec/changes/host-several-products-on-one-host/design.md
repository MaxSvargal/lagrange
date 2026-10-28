## Decisions

- **The inventory lists products.** `lagrange_products: [...]` with
  per-product vars. One product means today's layout.
- **Shared Postgres cluster, one database and role per product.** It
  reuses the per-product names from `own-names-by-their-reader`.

## Reuse record

- Caddy `import` for site files.
- The `own-names-by-their-reader` derivations.
- The molecule backups scenario, extended to two products.

## Enforcement

Molecule scenarios keyed `deployment/FR-094/S1` to `S3`.

## Risks / Trade-offs

- **Noisy neighbours.** Mitigation: each product keeps its own slice and
  memory limits.
