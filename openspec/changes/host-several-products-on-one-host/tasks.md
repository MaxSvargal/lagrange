## 1. Multi-product host

- [ ] 1.1 Inventory with `lagrange_products`, per-product role loop and shared roles once. Verify: molecule test keyed `deployment/FR-094/S1`; oracle: a one-product inventory renders today's files.
- [x] 1.2 Port overlap check at converge. Verify: test keyed `deployment/FR-094/S2`.
  - Decided 2026-10-29: `lagrange_products` is a list of `{name, slots: {SLOT: {port_base, dist_port}}}` in the inventory's `all` vars or a `group_vars/all` file. `mix host.converge` refuses, before installing or running anything, any port two products both claim as a port base or dist port (`LagrangeHost.Inventory.port_overlap/2`); ports are compared by equality, since a slot's width is not declared.
- [ ] 1.3 Backups, drills, alerts and the marker over every product. Verify: test keyed `deployment/FR-094/S3`.
- [ ] 1.4 Per-product database grants, file modes and deploy locks. Verify: tests keyed `deployment/FR-094/S4`, `S5`; oracle: a refused `psql` connection, a permission-denied read and two overlapping lock holders.
  - Done 2026-10-29: deploy locks are already per product (`/run/<p>/deploy.lock`); test keyed `deployment/FR-094/S5` holds two products' locks at once and refuses a second deploy of one. Remaining: per-product database grants (`REVOKE CONNECT ... FROM public`, each role owning only its database) and the file modes, keyed `S4` in a two-product molecule scenario.
- [ ] 1.5 Backup failure isolation and product removal. Verify: tests keyed `deployment/FR-094/S6`, `S7`; oracle: the completed dumps, the alert text and the kept paths.
