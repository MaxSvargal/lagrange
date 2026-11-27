## 1. One write

- [x] 1.1 Write a test first in `packages/lagrange_loop/test/lagrange/loop/verdict_react_save_test.exs`: 20 tasks call `Lagrange.Loop.VerdictReact.save!/2` on one path at once, each with its own state; none raises, and the file then decodes to one of the 20 states whole. It is red with the fixed `.tmp` name. Then add `Gatehouse.AtomicFile.write!/2` with its own test in `packages/gatehouse/test/gatehouse/atomic_file_test.exs` (a write over an existing file, a missing directory made, a failed rename leaving no temporary behind), and make `save!/2` call it. Verify both tests. {tokens: 35000}
  Fault-injection plan: give `write!/2` a fixed temporary name; the 20-writer case raises `:enoent`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/verdict_react_save_test.exs`.
  Fault-injection: gave `write!/2` a fixed temporary name; the 20-writer case raised `File.RenameError` with `:enoent`. Before the fix it was red the same way; after it, green three runs of three.
- [x] 1.2 Move the other temp-then-rename writes in `gatehouse`, `gatehouse_openspec` and `lagrange_loop` onto `Gatehouse.AtomicFile.write!/2`, keeping each caller's encoding and path, and make the observability agent's temporary name unique in place. Verify `git grep -n -E 'File\.rename' -- 'packages/gatehouse*/lib/**' 'packages/lagrange_loop/lib/**'` lists only `atomic_file.ex` and renames that are not writes, and the suites of the four packages. {no-behavior: callers keep their files and encodings} {tokens: 40000}
  The grep lists moves only, and `Gatehouse.HeavyRun.Records`, whose temporary is already unique per token and whose failed rename a host seat tolerates, so it is kept. The suites fail only on cases that fail on the base too: `Gatehouse.DocsReadsTest` (a path past the file-name limit), `Gatehouse.OpenSpec.ClaudePluginStopTest` (the plugin registers `Stop`), `Lagrange.Observability.RunsTest` (a fixed 2026-11-24 start is past the stale window) and `Lagrange.Loop.SwitchesTest` (`inbox` takes switches).

## 2. Gates

- [x] 2.1 Run `mix gatehouse.openspec.task_commit write-every-state-file-through-one-rename --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
