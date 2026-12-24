## 1. The item

- [ ] 1.1 Write `gates/FR-1588/S1` to `S4` first in `ops/test/canary_removal_item_test.exs` over a fixture framework repository of two commits and fixture product mirrors, as `canary_removed_package_test.exs` builds them; red while no item opens. Then add the rename half of the removed set, the read of the product's `main` by its estate repo row, and the item, beside `removed/2` in `ops/lib/canary.ex`. Verify the file and `canary_removed_package_test.exs` pass. {after: refuse-removing-a-module-a-product-still-names} {tokens: 50000} {tier: standard}
  Verify: `mix test ops/test/canary_removal_item_test.exs ops/test/canary_removed_package_test.exs` passes; it holds `gates/FR-1588/S1`, `S2`, `S3` and `S4`.
  Fault-injection plan: ops/lib/canary.ex -- key the item by module alone: S1 and S4 fail when two products name it
  Caught-by plan: `canary_removal_item_test.exs` S1 and S4
  Oracle: an item opened on every product, named or not, passes S1 and fails S3.

## 2. The hold and the waiver

- [ ] 2.1 Write `gates/FR-1589/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_removal_hold_test.exs` with a fixture queue; red while the branch lands. Then hold the branch by `Land.hold/3` while its item is open and lift it when the check closes the item. Verify the file. {after: 1.1} {tokens: 40000} {tier: standard}
  Verify: `mix test packages/gatehouse_openspec/test/gatehouse/open_spec/land_removal_hold_test.exs` passes; it holds `gates/FR-1589/S1` and `S2`.
  Fault-injection plan: land.ex -- lift the hold when the item opens: S1 fails because the branch lands
  Caught-by plan: `land_removal_hold_test.exs` S1
- [ ] 2.2 Write `gates/FR-1589/S3` first in `packages/lagrange_loop/test/lagrange/loop/waive_removal_test.exs`; then add `mix lagrange.loop waive KEY --reason TEXT`: close the item, lift the hold, append the reason to the removing change's `tasks.md`. Verify the file. {after: 2.1} {tokens: 35000} {tier: standard}
  Verify: `mix test packages/lagrange_loop/test/lagrange/loop/waive_removal_test.exs` passes; it holds `gates/FR-1589/S3`.
  Fault-injection plan: waive closes the item and keeps the hold: S3 fails because the branch stays held
  Caught-by plan: `waive_removal_test.exs` S3

## 3. Gates

- [ ] 3.1 Name the item, the hold and the waiver in the canary step's fix line in `ops/lib/gates.ex` and in `docs/agents/gates.md`. Run `mix precommit`, `mix gatehouse.openspec.ids` and `mix openspec.check`. Verify each exits 0. {after: 2.2} {no-behavior: documentation and gate runs} {tokens: 8000} {tier: standard}
