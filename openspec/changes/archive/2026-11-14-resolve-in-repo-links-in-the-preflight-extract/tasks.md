## 1. Preflight resolves in-repository links

- [x] 1.1 Write `coding-loop/FR-386/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/preflight_test.exs` over a fixture repository whose `openspec/schemas` is a link to a schema directory elsewhere in the repository; S1 and S3 red on the base (S2 crashed `erl_tar` with `unsafe_symlink`). Then add the link resolution and the first-line finding of design D1 and D2 to `Lagrange.Loop.Preflight`. Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/preflight_test.exs`. Oracle: S1 returns no reason; S2 finds no outside file in the extract; S3 reads the finding on line one.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/preflight.ex -- a link that leaves the repository was not excluded from the archive (`:outside` kept nothing)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/preflight_test.exs:163 -- "a link that points outside the repository is not followed"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/preflight.ex -- `archive_paths/2` returned only `openspec` (the base behavior)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/preflight_test.exs:156 -- "a schema behind a link inside the repository validates in the extract"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/preflight.ex -- `refusal/2` joined the finding after a newline
  Caught-by: packages/lagrange_loop/test/lagrange/loop/preflight_test.exs:193 -- "a refusal carries its first finding on its first line"
