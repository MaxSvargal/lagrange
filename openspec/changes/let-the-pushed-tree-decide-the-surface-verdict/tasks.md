## 1. Verdict

- [x] 1.1 Judge stale and unhidden rows without the product read, and report what only the product read moves. Verify: test keyed `testing/FR-305/S4`; oracle: `mix gatehouse.step package_surface` exits 0 with `tmp/canary` empty, whole, at a product's parent commit, and with either product alone, and exits 1 in the first two of those on a `dead` row naming no function.
- [x] 1.2 Record `LagrangeTestKit.migration_paths/0` as a `product` row. Verify: `mix gatehouse.surface --write` with both clones present changes only that row; oracle: `mix gatehouse.step package_surface` exits 0 with and without the clones.
