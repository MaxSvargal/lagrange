## 1. The index

- [x] 1.1 Write `coding-loop/FR-1874/S1` to `S7` first in `packages/lagrange_loop/test/lagrange/loop/code_index_test.exs`; all red on the base, which has no `Lagrange.Loop.CodeIndex`. Then add `Lagrange.Loop.CodeIndex` and `mix lagrange.where` (design D1 to D4). Verify the file passes on the gate host. Oracle: an index that reparses every file fails S5. {tokens: 30000} {tier: standard}
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/code_index.ex -- the mtime key ignored: S5; the row bound removed: S6; the alias map dropped: S7
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/code_index.ex -- a rebuild ignores the stored size and mtime key and parses every file again
  Caught-by: packages/lagrange_loop/test/lagrange/loop/code_index_test.exs -- "a rebuild reads only files whose size or mtime changed and drops deleted files"

## 2. The coder's command

- [x] 2.1 Write `coding-loop/FR-1875/S1` first in `packages/lagrange_loop/test/lagrange/loop/code_index_prompt_test.exs`; red on the base prompt. Then name `mix lagrange.where QUERY` in `<long_jobs>` of `packages/lagrange_loop/lib/lagrange/loop/prompt.ex` and its fixture. Verify the file passes. {after: 1.1} {tokens: 5000} {tier: standard}
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/prompt.ex -- the sentence removed: S1
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prompt.ex -- the `mix lagrange.where` sentence is removed from the coder prompt
  Caught-by: packages/lagrange_loop/test/lagrange/loop/code_index_prompt_test.exs -- "the coder prompt names the code index command and the task resolves"

## 3. Gates and the measure

- [ ] 3.1 Run `MIX_ENV=test mix compile --warnings-as-errors`, `mix openspec.check` and the lane gate's precommit on the check host. Verify each exits 0. {after: 2.1} {no-behavior: gate runs; no logic} {tokens: 8000} {tier: standard}
- [ ] 3.2 Count the characters of grep and sed output in the next 40 coder transcripts and record them in `docs/agents/measurements.md` as MEASURED. {after: 3.1} {no-behavior: a measurement} {tokens: 5000} {tier: standard}
