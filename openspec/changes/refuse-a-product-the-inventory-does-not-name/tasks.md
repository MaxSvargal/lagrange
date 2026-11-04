## 1. Refusal

- [x] 1.1 Add `foreign_products.yml` and the `pre_tasks` entry; verify `deployment/FR-094/S8`; oracle: the `products` scenario's refusal block names `ghost`.
- [x] 1.2 Make `removed.yml` stop only named products; verify `deployment/FR-094/S7`; oracle: `ghost` stops only with `lagrange_products_removed: [ghost]`.

## 2. Conditionals

- [x] 2.1 Remove the embedded templates from the firewall and WireGuard conditionals; oracle: an inventory without `lagrange_product` passes the firewall role under ansible-core 2.18.6, and the test that scans role conditionals passes.
