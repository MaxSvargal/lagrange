## 1. The effect key (`coding-loop/FR-1625`)

- [ ] 1.1 Write `coding-loop/FR-1625/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/effect_test.exs` over a fixture OpenSpec tree; S2 is red on the base (no reader of `effect:`). Then add the key to the change metadata reader and the check row. {tokens: 35000}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/effect_test.exs` green (run on the check host).
  Fault-injection: accept `after: "72h"` (caught by the third change of S2); compare the metric case-insensitively against a different name (caught by S2).
  Caught-by: `coding-loop/FR-1625/S1`, `S2`.

## 2. The due check (`coding-loop/FR-1626`)

- [ ] 2.1 Write `coding-loop/FR-1626/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/effect_check_test.exs` over a fake clock, a fake land log and a fake command; all are red on the base. Then add the plan entry at landing, the tick check, the `effect` row and the item, and `effect_commands:` in the host profile. {tokens: 55000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/effect_check_test.exs` green (check host).
  Fault-injection: check before the due time (caught by S1's first tick); check twice (caught by S2's second tick); count an exit non-zero as a value 0 (caught by S3).
  Caught-by: `coding-loop/FR-1626/S1`, `S2`, `S3`.

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate check-a-landings-named-effect-at-its-due-time --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000}
