## 1. Migration check

- [x] 1.1 Move `Lagrange.Hosting.Publish.MigrationClassifier` to `packages/lagrange_kernel/lib/lagrange/platform_migration_classifier.ex` as `Lagrange.Platform.MigrationClassifier` with its tests, update hosting's callers, and leave a deprecated `defdelegate` module in `lagrange_hosting`; verify `mix test` in both packages and `mix gatehouse.surface`.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_migration_classifier.ex -- `Sourceror.to_string/1` called without `locals_without_parens: @migration_locals`
  Caught-by: packages/lagrange_kernel/test/lagrange/platform/migration_classifier_without_mix_test.exs:22 -- "a drop is classified and quoted as written, with Mix unavailable"
- [x] 1.2 Port axonn's `apps/axonn/dev/mix_tasks/migrations.check.ex` to `lagrange.migrations.check` in `packages/lagrange_kernel/lib/mix/tasks/`, with `--base` and `--paths` in place of `Gatehouse.ChangedFiles` and the `apps|packages` regex; port axonn's `test/mix_tasks/migrations_check_test.exs` onto a fixture git repo in `packages/lagrange_kernel/test/lagrange/migrations_check_test.exs`, opening with `# protects: deployment/FR-235, deployment/FR-072`; verify `deployment/FR-235/S1` to `S3` and `deployment/FR-072/S1`. Planned fault: read every migration rather than those added since the base; S3 must fail.
  Fault-injection: packages/lagrange_kernel/lib/mix/tasks/lagrange.migrations.check.ex -- every `*.exs` under the migration directories read in place of `added/2`
  Caught-by: packages/lagrange_kernel/test/lagrange/migrations_check_test.exs:73 -- "a drop the base already holds is not read"
- [x] 1.3 Run the task in Lagrange's precommit over `packages/*/priv/repo/migrations`; verify `mix precommit`.
  {no-behavior: adds the `migrations.check` step to `Ops.Gates`, scoped to the migration directories, the task and the classifier; the bare run checks 0 new migrations}

## 2. Template comments

- [x] 2.1 Port `lint.template_comments.ex` to `lagrange_gen.check_comments` with `--forbid` and `--guide` and no axonn pattern; port its case from axonn's `test/mix_tasks/gate_fixes_test.exs` to `packages/lagrange_gen/test/lagrange_gen/check_comments_test.exs` with `# protects: platform/FR-217`; verify `platform/FR-217/S1` to `S3`. Planned fault: skip `<%!-- --%>` comments; a fixture holding `<%!-- scaffold --%>` must be refused.
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange_gen.check_comments.ex -- both `<%!--` patterns made unmatchable, so the block comments are skipped
  Caught-by: packages/lagrange_gen/test/lagrange_gen/check_comments_test.exs:16 -- "a comment about the generator fails with its file, line and text"
- [x] 2.2 Add the task bare to Lagrange's precommit list; verify `mix precommit` passes over `priv/base`, fixing any comment it names.
  {no-behavior: adds the `check_comments` step to `Ops.Gates`; the bare run over `priv/base` names no comment, so nothing needed rewriting}

## 3. Tier table

- [x] 3.1 Port `openspec_check/tier_table.ex` to `lagrange_test_kit.tier_table` with `--doc` and `--write`, over `LagrangeTestKit.Tiers.all/0`, without the `AxonnWeb.BrowserCase` case or the row floor; port the "tier table" cases of axonn's `test/mix_tasks/openspec_check_test.exs` to `packages/lagrange_test_kit/test/lagrange_test_kit/tier_table_test.exs` with `# protects: testing/FR-031`; verify `testing/FR-031/S4`. Planned fault: compare only tags, not switches; S4's hand-edited switch must fail.
  Fault-injection: packages/lagrange_test_kit/lib/mix/tasks/lagrange_test_kit.tier_table.ex -- the differing-row filter `line != render(tier)` replaced by `tier == nil`, so only tags are compared
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/tier_table_test.exs:32 -- "a hand-edited switch fails naming its row, and --write restores it"
- [x] 3.2 Add it to Lagrange's `list(:openspec_check)` and regenerate `docs/agents/testing.md`'s table with `--write`; verify `mix openspec.check`.
  {no-behavior: adds the `tier table` step to `list(:openspec_check)`; `ops/tiers.exs` now says where the web tiers run, and `--write` rewrote the table in registry order with the two tiers it lacked}

## 4. Doc reads

- [x] 4.1 Port `docs.reads.ex` to `gatehouse.docs_reads`, reading `docs:` from `.gatehouse.exs`, `$CLAUDE_CONFIG_DIR` and `--projects`; port axonn's `test/mix_tasks/docs_reads_test.exs` to `packages/gatehouse/test/gatehouse/docs_reads_test.exs` with `# protects: verification/FR-1076`; verify `verification/FR-1076/S1` and `S2`. Planned fault: match the escaped path as a substring rather than a prefix; S2 must fail.
  Fault-injection: packages/gatehouse/lib/gatehouse/docs_reads.ex -- `transcript_dirs/2` keeps a directory whose name contains the escaped path
  Caught-by: packages/gatehouse/test/gatehouse/docs_reads_test.exs:41 -- "a directory named after another repository's path is not counted"

## 5. Sandboxes double

- [x] 5.1 Port `fakes/hosting/sandboxes/fake.ex` to `packages/lagrange_hosting/dev/fakes/sandboxes_fake.ex` as `Lagrange.Hosting.Sandboxes.Fake` on the `Lagrange.Fake` contract, and add `dev/fakes` to the package's `:dev` and `:test` paths; test in `packages/lagrange_hosting/test/lagrange/hosting/sandboxes_fake_test.exs` with `# protects: hosting/FR-007`; verify `hosting/FR-007/S1` and `S2`. Planned fault: keep axonn's global table; S2 must fail.
  Fault-injection: packages/lagrange_hosting/dev/fakes/sandboxes_fake.ex -- one Agent registered under the module name in place of the state found along `$callers`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/sandboxes_fake_test.exs:31 -- "a failure another test set for the same ref is not seen"

## 6. Gates

- [x] 6.1 Run `openspec validate move-the-migration-check-and-dev-doubles-to-their-packages --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `mix precommit`; verify all pass, and that the moved code holds no `axonn` word.
  {no-behavior: runs the gates; strict validation, ids, `mix openspec.check` and `mix precommit` pass, the four scenarios now linked left `ops/baselines/unlinked_scenarios.baseline`, and no moved file says axonn}
