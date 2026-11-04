## 1. The kit's build path

- [x] 1.1 Pick the kit's `build_path` beside `lockfile` and `deps_path`. Verify: `platform/FR-107/S1` and `S2` in `packages/lagrange_web_kit/test/lagrange_web_kit/build_path_test.exs`, oracle `Mix.Project.build_path/0` printed by a subprocess in a fake product's `deps/lagrange/packages/lagrange_web_kit` and in a fake workspace.
  Fault-injection: packages/lagrange_web_kit/mix.exs -- dropped `build_path: build_path()` (the code before this task)
  Caught-by: packages/lagrange_web_kit/test/lagrange_web_kit/build_path_test.exs -- from a product's deps the kit builds under the product's _build
