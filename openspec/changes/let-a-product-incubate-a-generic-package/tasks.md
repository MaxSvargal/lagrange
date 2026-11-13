## 1. The layer check

- [x] 1.1 Write `platform/FR-255/S1` and `S2` first in `packages/gatehouse/test/gatehouse/graph/incubating_test.exs` over a fixture layer map and fixture files; S1 is red while `Layers.kind/4` knows only `:sideways`, `:private` and `:upward`. Then read the `incubating:` key of `ops/layers.exs` and add the `:incubating` kind of design D2 to `Gatehouse.Graph.Layers` and the `layers` gate, with the header comment of `ops/layers.exs`. Verify S1, S2 and the existing `layers` tests. Fault-injection plan: report a reference to a public module of a second incubating directory; S1 counts two violations and fails. Oracle: the expected count is written by hand from the fixture's three references. {tokens: 70000}
  - Fault-injection: report every reference from an incubating file as `:incubating`, including to a public module of a second incubating directory.
  - Caught-by: `platform/FR-255/S1` in `packages/gatehouse/test/gatehouse/graph/incubating_test.exs` (3/4 passed under the fault, S1 failed); the end-to-end case in `ops/test/gates/incubating_layers_test.exs` reads the key through `Ops.Layers.violations/3`.
- [x] 1.2 Write `platform/FR-255/S3` and `S4` first in the same file; S3 is red while a listed directory is not looked at. Then add the Mix project test (`mix.exs`, `test` directory) of design D3 to the `layers` gate. Verify S3, S4 and the existing `layers` tests. Fault-injection plan: test only for `mix.exs`; S3 passes the directory with no `test` and fails. Oracle: S4 compares the violation count before and after moving a row, computed on the same fixture files. {tokens: 40000}
  - Fault-injection: test only for `mix.exs` in `incubating_problems/3`.
  - Caught-by: `platform/FR-255/S3`, which names `packages/shop_regs` for its missing `test` directory (by construction of its expected list; not run under the fault).

## 2. The decision

- [x] 2.1 Add the line on incubating packages to `docs/agents/conventions.md` and the "Amended by" line to ADR 0012, and check ADR 0013 against the proposal's quote. Verify `openspec validate let-a-product-incubate-a-generic-package --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check` exit 0. {no-behavior: documents and gate runs; no logic} {tokens: 15000}
