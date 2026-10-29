## 1. Requirements

- [x] 1.1 Add `agents/FR-490`, `agents/FR-491`, `sandbox/FR-109`, `sandbox/FR-111`, `sandbox/FR-253` and `sandbox/FR-257` to a new `hosting` capability, and `routing/FR-034`, `FR-040`, `FR-041`, `FR-042`, `FR-043`, `FR-047` and `FR-049` to a new `hosting-routing` capability, each with its scenarios. Verify: `openspec validate adopt-the-hosting-requirements` passes. {no-behavior: spec text only}
  - Owner decision 2026-10-29: "Yes, resolve specs too. Do not block on it." The requirements move from the product's specs to these, and the product deletes the duplicate tests it kept as their link.
  - Decided 2026-10-29: every requirement keeps its product id; the mapping is in design.md.

## 2. Links

- [x] 2.1 Tag the thirteen `lagrange_hosting` twins with the scenarios they grade. Verify: `mix openspec.check` reports no unlinked scenario beyond the baseline.
- [x] 2.2 Port the product tests with no twin: Docker defaults (`sandbox/FR-109/S1`--`S3`, `S6`, `S7`), the rename (`routing/FR-040/S2`), concurrent allocation (`routing/FR-041/S2`) and the phase times (`sandbox/FR-257/S1`). Verify: tests keyed by those scenarios pass.
  - Decided 2026-10-29: the concurrency port commits its rows, so it allocates under a name no other test uses; with "Sunny Harbor" two label tests failed.
  - Decided 2026-10-29: `sandbox/FR-111/S1`, `S2` and `S5` take baseline rows. They need a product's materializer, Docker publish or runtime config, which this repository has none of.
  - Decided 2026-10-29: the thirteen tagged twins and four ports passed three runs in a row (70 tests).
  - Decided 2026-10-29: `wiring_test.exs` refutes `AXONN_` in an upgraded product, which `source_rules` read as an old name; it takes a row in `ops/baselines/old_names.tsv`.
