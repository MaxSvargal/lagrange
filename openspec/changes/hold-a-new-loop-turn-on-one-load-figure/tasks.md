## 1. One figure

- [ ] 1.1 Write `coding-loop/FR-924/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/load_admission_one_figure_test.exs` (a scripted reader with load, share and ceiling); S1 and S2 are red on a base that has `coding-loop/FR-618` and `coding-loop/FR-859` built apart. Then pass the bound's figure to the ceiling hold in `packages/lagrange_loop/lib/lagrange/loop/load_admission.ex` (design D1, D2). Verify the new file and the other `load_admission_*_test.exs` files pass. {after: admit-coders-and-agents-by-measured-load} {tokens: 20000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/load_admission.ex -- the ceiling hold reads the machine load again
  Caught-by: packages/lagrange_loop/test/lagrange/loop/load_admission_one_figure_test.exs -- "coding-loop/FR-924/S1 a busy host with a quiet loop starts a turn"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/load_admission.ex -- the spawn check scaled by the share
  Caught-by: packages/lagrange_loop/test/lagrange/loop/load_admission_one_figure_test.exs -- "coding-loop/FR-924/S4 a spawn reads the machine"

## 2. Gates

- [ ] 2.1 Run the lane gate on the check host, `mix gatehouse.openspec.check` and `openspec validate hold-a-new-loop-turn-on-one-load-figure --strict`. Verify each exits 0. {after: 1.1} {no-behavior: gate runs; no logic} {tokens: 8000}
