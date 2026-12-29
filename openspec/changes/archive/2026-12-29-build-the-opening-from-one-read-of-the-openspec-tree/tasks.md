## 1. Roadmap takes a tree (`coding-loop/FR-1581`)

- [x] 1.1 Write `coding-loop/FR-1581/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/roadmap_test.exs`; S1 is red on the base (the option is ignored, the tree is loaded again). Then add the `tree:` option to `Roadmap.build/3`. Fault-injection plan: ignore the option (caught by S1); use the option but drop `settings` (caught by S2). {tokens: 25000}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH=../../deps mix test test/gatehouse/open_spec/roadmap_test.exs` green (run on the check host).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/roadmap.ex -- ignore the option, so the tree is loaded again; S1 fails (run on the base before the change: red).
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/roadmap_test.exs -- S1

## 2. The opening reads once

- [x] 2.1 After 1.1 and once `Opening` is on main, write `coding-loop/FR-1581/S3` first in `packages/lagrange_loop/test/lagrange/loop/opening_test.exs`, red while `Opening.build` loads the tree more than once. Then load the tree at the start of `Opening.build` and pass it down. Fault-injection plan: load once but let one helper load again (caught by S3). {tokens: 30000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH=../../deps mix test test/lagrange/loop/opening_test.exs` green (run on the check host).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/opening.ex -- load the tree at the start but let one helper load it again; S3 fails (run before the change: proposals empty).
  Caught-by: packages/lagrange_loop/test/lagrange/loop/opening_test.exs -- S3

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate build-the-opening-from-one-read-of-the-openspec-tree --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000}
