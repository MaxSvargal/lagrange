## 1. The journal (ship now)

- [x] 1.1 Add `Gatehouse.Lessons` with D1's journal and D2's scrub, and keep a failed step's first error line on its result; verify `verification/FR-1013/S1` to `S4` with fixture outputs holding an environment value, a key-shaped token and a temporary path; oracle: with the scrub removed, S2's row holds the value.
  Verify: `packages/gatehouse/test/gatehouse/lessons_test.exs` passes S1 to S4; the failed result's `message` already holds the step's output, so the first error line is read from it.
  Fault-injection: packages/gatehouse/lib/gatehouse/lessons.ex -- `env_values(env)` dropped from `scrub/2`
  Caught-by: packages/gatehouse/test/gatehouse/lessons_test.exs -- "an environment value, a key-shaped token and a temporary path are scrubbed" (row held `hunter2-secret`)
- [x] 1.2 Call it beside `Gatehouse.Catches.record/3`; verify `verification/FR-1013/S5` and `S6` with a fixture checkout; oracle: a failed step leaves `git status` clean.
  Verify: the call landed with 1.1 in `Gatehouse.Gates`; `lessons_test.exs` passes S5 (`git status --porcelain` empty after a failed step) and S6.
  Fault-injection: packages/gatehouse/lib/gatehouse/lessons.ex -- `enabled?(root)` in `writes?/2` became `true`
  Caught-by: packages/gatehouse/test/gatehouse/lessons_test.exs -- "a repository without a ledger gets no row and no ledger"
- [x] 1.3 Append the deploy outcome row from `mix host.deploy` and add `mix lagrange.lessons add`; verify `verification/FR-1014/S1` to `S3` with a stub deploy runner; oracle: an `ok` deploy appends nothing.
  Verify: `packages/lagrange_host/test/host_deploy_lessons_test.exs` passes S1 and S2 with a stub runner; `packages/lagrange_gen/test/mix/tasks/lagrange_lessons_test.exs` passes S3. `host.deploy` reaches `Gatehouse.Lessons` where it is loaded, recorded in `ops/layers.exs` `reaches`. The whole `mix lagrange.lessons` task lands here; 2.1 verifies its promotion.
  Fault-injection: packages/lagrange_host/lib/mix/tasks/host.deploy.ex -- `{nil, nil} -> :ok` became `{nil, nil} -> lesson.("deploy: ok")`
  Caught-by: packages/lagrange_host/test/host_deploy_lessons_test.exs -- "a good deploy appends nothing"
- [x] 1.4 Commit an empty `openspec/lessons.tsv` and add `openspec/lessons.tsv merge=union` to `.gitattributes`; verify by `bookkeeping.attributes` passing and a fixture merge of two sides keeping both rows.
  Verify: `git check-attr merge openspec/lessons.tsv` reads `union`; a scratch repository with this `.gitattributes` merged a branch row `r-b` into `main`'s `r-main` with both kept; `mix precommit` green. {no-behavior: attributes and an empty file}

## 2. Promotion and drafts

- [x] 2.1 Add `mix lagrange.lessons` promotion, grouping and drafts; verify `verification/FR-1015/S1` to `S5` and `verification/FR-1017/S1` and `S2` with fixture journals and ledgers; oracle: with the cap removed, S4 prints three drafts.
  Verify: the task landed with 1.3; `packages/lagrange_gen/test/mix/tasks/lagrange_lessons_test.exs` passes FR-1015/S1 to S5 and FR-1017/S1, S2.
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange.lessons.ex -- `Enum.split(wanted, max(cap - MapSet.size(drafted), 0))` became `Enum.split(wanted, length(wanted))`
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_lessons_test.exs -- "the weekly cap prints two drafts and names the third"

## 3. Guards and citations

- [x] 3.1 Add `Gatehouse.OpenSpec.Lessons` and the archive step's `guarded` rows; verify `verification/FR-1016/S1` to `S4` with a fixture tree; oracle: S2's change, guarded by `AGENTS.md`, passes on `main`.
  Verify: `packages/gatehouse_openspec/test/gatehouse/open_spec/lessons_test.exs` passes S1 to S4; `Lagrange.Loop.Finish.archive/2` reads the entries before `openspec archive` and calls `Gatehouse.Lessons.guard/2` after it. On `main` no check reads `lessons:`, so S2's change passes there.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lessons.ex -- `String.ends_with?(check, ".md") ->` became `false ->`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/lessons_test.exs -- "a prose guard fails naming the change and the entry"
- [x] 3.2 Add `Gatehouse.OpenSpec.Citations`; verify `verification/FR-1018/S1` to `S4` with a fixture tree; oracle: S1's citation past a file's end passes on `main`.
  Verify: `packages/gatehouse_openspec/test/gatehouse/open_spec/citations_test.exs` passes S1 to S4; a change counts from the date `learn-from-each-incident` is archived, so none counts before then. On `main` no check reads citations, so S1 passes there.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/citations.ex -- `if last > length, do:` became `if false, do:`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/citations_test.exs -- "a line past the file's end fails naming the citation and the length"
- [x] 3.3 List both checks under `openspec_check`; verify by `mix openspec.check` passing over the tree with every change before this one exempt.
  Fault-injection: ops/lib/gates.ex -- the `citations` step removed from `list(:openspec_check)`
  Caught-by: ops/test/learn_steps_test.exs -- "openspec_check lists the lessons and citations checks"
