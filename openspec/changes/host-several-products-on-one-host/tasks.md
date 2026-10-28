## 1. Multi-product host

- [ ] 1.1 Inventory with `lagrange_products`, per-product role loop and shared roles once. Verify: molecule test keyed `deployment/FR-094/S1`; oracle: a one-product inventory renders today's files.
- [ ] 1.2 Port overlap check at converge. Verify: test keyed `deployment/FR-094/S2`.
- [ ] 1.3 Backups, drills, alerts and the marker over every product. Verify: test keyed `deployment/FR-094/S3`.
- [ ] 1.4 Per-product database grants, file modes and deploy locks. Verify: tests keyed `deployment/FR-094/S4`, `S5`; oracle: a refused `psql` connection, a permission-denied read and two overlapping lock holders.
- [ ] 1.5 Backup failure isolation and product removal. Verify: tests keyed `deployment/FR-094/S6`, `S7`; oracle: the completed dumps, the alert text and the kept paths.
