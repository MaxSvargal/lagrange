## 1. The removed set and the product read

- [ ] 1.1 Write `gates/FR-1583/S1` and `S3` first in `ops/test/canary_removed_module_test.exs` over a fixture framework repository of two commits and a fixture product checkout, as `ops/test/canary_removed_package_test.exs` builds them; S1 is red today. Then add the snapshot half of the removed set (design D1) and the product read (design D2) to `ops/lib/canary.ex`, beside `removed/2`, reusing its fetch. Verify the file and `canary_removed_package_test.exs` pass. {tokens: 40000}
  Fault-injection plan: ops/lib/canary.ex -- skip the product's own definitions: S3 fails because the product's module refuses
  Oracle: a read that greps the module name as text passes S1 and fails a case where the name appears only in a comment.
- [ ] 1.2 Write `gates/FR-1583/S2` first in the same file with a fixture package whose `mix.exs` drops `test/support` from `elixirc_paths(:test)` for a dependency; red after 1.1. Then add the compile-path half of the removed set by design D1. Verify the file passes. {after: 1.1} {tokens: 35000}
  Fault-injection plan: ops/lib/canary.ex -- read `elixirc_paths` with the package as the top project: S2 passes the push because the paths still list `test/support`
  Oracle: a set made of deleted files only passes S1 and fails S2.

## 2. Docs and gates

- [ ] 2.1 Name the module refusal in the canary step's description and fix line in `ops/lib/gates.ex`, and in `docs/agents/gates.md`. Run the lane gate and `mix openspec.check`. Verify each exits 0. {after: 1.2} {no-behavior: documentation and gate runs} {tokens: 6000}
