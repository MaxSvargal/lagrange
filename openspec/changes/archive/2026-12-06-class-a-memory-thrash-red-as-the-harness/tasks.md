## 1. The harness class (`coding-loop/FR-1590`)

- [x] 1.1 Write `coding-loop/FR-1590/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/harness_class_test.exs` with failure summaries and pressure readings as data; S1 is red on the base (the run is classed real). Then add the classing function, the `harness_pressure` setting, the single rerun and the held second red. Fault-injection plan: ignore the pressure (caught by S2); ignore assertion failures (caught by S3); class a ceiling halt harness (caught by S4); rerun without limit (caught by S5). {tokens: 45000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH=../../deps mix test test/lagrange/loop/harness_class_test.exs` green (on the check host).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/harness_class.ex -- drop the pressure clause of classify/3
  Caught-by: packages/lagrange_loop/test/lagrange/loop/harness_class_test.exs:49 -- "the same failures on a calm seat stay real"

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate class-a-memory-thrash-red-as-the-harness --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000}
