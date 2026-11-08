## 1. The step

- [x] 1.1 Write `testing/FR-1119/S1` to `S3` first in `ops/test/gates/tree_guards_test.exs`; all red on `main`, where the two guards lack the tag and no `tree_guards` step exists. Then add `@moduletag closure: :tree` to the two guards, `Ops.Gates.Runs.tree_guards/0` and the `tree_guards` step in `Ops.Gates`. Verify the file and `ops/test/gates`. Oracle: with the tag removed from a guard S1 fails; with the step's `paths:` widened to everything S3 fails.
  Fault-injection: ops/test/promoted/make_the_framework_tests_open_source_ready/package_tests_test.exs -- the `closure: :tree` tag removed; the test file went red (2 of 3 passed) and the restored file passed 3 of 3.
  Caught-by: ops/test/gates/tree_guards_test.exs -- "a package edit leaves the named guards without a pass".
- [x] 1.2 Add the one-line rule to `docs/agents/testing-runs.md` with `(check: ops/test/gates/tree_guards_test.exs)`; run `mix precommit` and `mix openspec.check`.
  {no-behavior: documentation}
