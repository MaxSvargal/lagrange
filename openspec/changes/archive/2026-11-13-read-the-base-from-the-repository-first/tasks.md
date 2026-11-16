## 1. Resolve and report

- [x] 1.1 Write `testing/FR-1214/S1` and `S2` first in `packages/gatehouse/test/gatehouse/base_ref_test.exs`. Then add `Gatehouse.Base.resolve/1` and make `ref/1` call it. Verify S1, S2. {tokens: 30000}
Fault-injection: packages/gatehouse/lib/gatehouse/base.ex -- the GATEHOUSE_BASE clause in `resolve/1` is removed, so an explicit override is ignored.
Caught-by: `packages/gatehouse/test/gatehouse/base_ref_test.exs` (S2 fails, 18 of 19 pass).
- [x] 1.2 Write `testing/FR-1215/S1` and `S2` first in `packages/gatehouse/test/gatehouse/base_source_test.exs`. Then print and record the source. Verify S1, S2. {tokens: 30000}
Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- `say_base/1` no longer asks `Base.override_warning/1`, so a differing override passes silently.
Caught-by: `packages/gatehouse/test/gatehouse/base_source_test.exs` (S2 fails, 2 of 3 pass).
- [x] 1.3 Write `testing/FR-1216/S1` first. Then add `mix gatehouse.base` (test `packages/gatehouse/test/mix/tasks/gatehouse_base_test.exs`) and use it in the plugin scripts that need a base. Verify S1. {tokens: 30000}
Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.base.ex -- `--ref` prints the source instead of the ref.
Caught-by: `packages/gatehouse/test/mix/tasks/gatehouse_base_test.exs` (the --ref test fails, 3 of 4 pass).
