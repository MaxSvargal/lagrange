## 1. The finding

- [x] 1.1 Create `packages/lagrange_loop/test/lagrange/loop/health_pass_landed_draft_test.exs` with a `# protects:` header for `coding-loop/FR-2044` and write `S1`, `S2` and `S3` first, red while no finding module exists. Then add `Lagrange.Loop.HealthPass.LandedDraft.findings/1` (scenario ids of each draft's `specs/**` against the base's `@tag scenario:` values) and add it to `HealthPass.run/2` beside `MainRed`. Verify the three scenarios and `health_pass*_test.exs` green. Oracle: a finding that matches requirement ids instead of scenario ids opens an item for `S2`'s draft and fails it. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/landed_draft.ex -- the finding counting a scenario id cited only by a test outside the base.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_landed_draft_test.exs -- `coding-loop/FR-2044/S2`.

## 2. Gates

- [x] 2.1 Run `mix precommit`, the `lagrange_loop` suite, `mix gatehouse.openspec.check` and `openspec validate flag-a-draft-whose-tests-landed --strict`; each exits 0. {no-behavior: gate runs} {tokens: 8000}
