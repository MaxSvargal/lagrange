## Why

Owner 2026-12-19: finished changes do not archive. In a product, changes
with every task ticked stayed unarchived for days and their dependents never
started (lane report `/home/gate/manual/lanes-1218/rsarch-1219.report`:
43, 40 and 18 unlinked scenarios on three finished changes). Three causes:

- `Gatehouse.OpenSpec.ScenarioLinks`
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/scenario_links.ex:578`) keys a test by `tests: [key_tags:]`
  (`subject`, `scenario`), while `docs/agents/conventions.md` told products
  to key scenarios by `@tag criterion:`. The results formatter
  (`LagrangeTestKit.ScenarioReport`) reads a second setting,
  `scenario_tags:`. Two settings for one vocabulary, and docs naming a third.
- `verification/FR-1002` refuses an agent's diff
  (`packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex:344`) that only adds
  `@tag scenario:` lines to existing tests, though such a diff changes no
  assertion; keying a test needed a person.
- `coding-loop/FR-269` parks a finished change
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1421`) whose archive check is red
  with a person item, even when the only reasons are scenarios the archived
  tree leaves unlinked: agent work no person was going to do.

## What Changes

- One vocabulary: `@tag scenario:` is the platform key, as the kit's
  formatter and the verification specs already use. `scenario_tags:` and
  `key_tags:` each default from the other, so a product that names its
  scenario tag otherwise sets one of them. `docs/agents/conventions.md` and
  the `lagrange-test-kit` skill say `@tag scenario:`.
- `verification/FR-1002`: an existing test file whose diff only adds lines
  keying a test by a key or scenario tag (string or list of strings) is no
  rewrite. Every other edit still blocks, an added skip tag included.
- `coding-loop/FR-269`: when every reason against the archive is a
  scenario-link or obligation-lock finding of the archived tree, the loop
  runs one repair task with them (`finish_repairs:` bounds it) and archives
  after it; any other reason still parks the change.
- Hotfix lgwatchfree-1220 (measured on 178, 2026-12-20): the archive commit
  runs no hook gate and the landing after it judges it; the watch starts a
  stable staging deploy in a unit of its own at the loop's weight; a run
  unit's `reap` stop step loads the build as it is and takes no build lock.
  Tasks 2.1 to 2.3; their requirement text is written on approval.
- Lane lgtidy-1229 (2026-12-29): a tag key given twice above one test is a
  finding of the link check (ExUnit keeps only the last, so five tests had
  each lost a scenario in this repository), and `mix gatehouse.openspec.archive`
  promotes a change's contract tests itself. Tasks 3.1 and 3.2.

## Capabilities

### Modified Capabilities
- `coding-loop`: `coding-loop/FR-269` sends an archive-only red to a repair run.
- `verification`: `verification/FR-1002` lets a key-only test diff pass.
- `testing`: `testing/FR-016` refuses a tag key given twice; `testing/FR-080` has the archive write its promotion rows.

## Impact

`packages/gatehouse/lib/gatehouse/tests/settings.ex`,
`packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex`,
`packages/lagrange_loop/lib/lagrange/loop/runner.ex`,
`packages/lagrange_loop/lib/lagrange/loop/finish.ex`, `staging.ex`, `watch.ex`,
`packages/lagrange_loop/priv/mix/loop_alias.exs`, the two docs above.
Already-parked changes keep their open `finish:CHANGE:archive_ready` person
item until it is closed; the next start then repairs them.
