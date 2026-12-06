## Context

Lagrange runs the tests a diff reaches (`packages/gatehouse/lib/gatehouse/tests/affected.ex:1`), keyed by each test's closure. A test that lists the tree by a `**` glob has no edge to the files it lists, so a new file it would judge selects nothing. The `:source_rules` step already reads the tree once for many text rules (`packages/gatehouse/lib/gatehouse/source_rules.ex:25`, `Gatehouse.SourceCache`), and `ops/lib/gates/source_rules.ex:1` says its rules are "the rules about source text that tests once read the tree to check".

## Evidence

1. The red main of 2026-11-29: `lagrange@2dc4f0ba6:packages/lagrange_loop/test/async_modules_test.exs:17` reads `Path.wildcard(Path.join(__DIR__, "**/*_test.exs"))`; the 178 prepush log `~/orch/hotfix-lgasyncfix-1129.prepush.log` shows `fails alone: test/async_modules_test.exs:26`, fixed by `249596064` in the modules.
2. Only a tagged test widens its closure: `lagrange@2dc4f0ba6:packages/gatehouse/lib/gatehouse/tests/closure.ex:103` filters `settings.tree`, the regex `@moduletag closure: :tree` (`packages/gatehouse/lib/gatehouse/tests/settings.ex:157`). 20 test files carry it; `ops/lib/gates/runs.ex:435` runs the `ops/test` ones as `tree_guards`.
3. The Lagrange `source_rules` step ran only on listed paths: `lagrange@2dc4f0ba6:ops/lib/gates.ex:592` to `:604`.
4. Inventory of Lagrange main `2dc4f0ba6` (lane report `~/orch/lgtreegate-1129.md` holds the table): 125 test files check source text. 15 of the 20 tagged files are among them; 6 rows are already duplicated by a gate step (`package_tests`, `quarantine`, `gate_answers`, `package_surface`, `web_kit_draws_nothing`, `dsl_cheat_sheets`). Whole-file `easy` moves: `ops/test/gates/package_tmp_dir_run_test.exs`, the `split_the_framework_into_its_own_repo` name tests, the `gatehouse_openspec` skill text tests (`lane_commands_skill`, `lane_push_skill`, `draft_ids_instruction`, `lane_protocol_blocked`, `orchestrator_skill`, `skill_disk`, `propose_skill`, `shipped_plugin_loop`), `one_key_rule`, `api_signal`, `stated_tier`, the `lagrange_host` name tests, `migration_placement`, `stated_tiers`, `ui_method_skill`, `one_git_call_site`.
5. RESHER main: 32 test files check source text; none is covered by a shipped rule, and RESHER's `.gatehouse.exs` has no `source_rules:` section. The list with targets is in the lane report.
6. `test_integrity` blocks an agent's commit whose test file loses assertion lines (`packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex:1`), so a moved test cannot be deleted by the lane; it is rewritten as its row's fixture test with at least its assertion lines.
7. The local prepush of Lagrange main `2b03eaa7e2` on 2026-12-05: `packages/gatehouse_openspec/test/gatehouse/open_spec/contract_fixture_test.exs:10` reads every `lib/**/*.ex` of its package as text and refuses a product path; hotfix `b510bc11fe` of 2026-12-04 added `"packages/*"` to `lane_new.ex`, ran 45 selected tests green, and `mix gatehouse.affected --since` selected 463 tests for that file but not this one, so the red waited a day for the full proof. Hotfix `206117d7a9` gave the test `# guards: lib/`; thirteen more tests that glob `lib/**` on one line carry no guard or tag.

## Goals / Non-Goals

Goals: no tree-reading guard is skipped by selection; text checks run on every gate in the one tree read of `:source_rules`; products declare the same rows. Non-goals: see the proposal.

## Decisions

- D1. Walkers are detected, not only tagged: a listing call beside a project path on one line (`packages/gatehouse/lib/gatehouse/tests/settings.ex:94`). A false positive costs a run only when a file is added or removed.
- D2. The listing is one key entry, `tree listing:`, the digest of every source and test path (`packages/gatehouse/lib/gatehouse/tests/closure.ex:116`), so a recorded pass of a walker falls when the listing moves and `--unpassed` cannot drop it.
- D3. Rows are data in their own file (`ops/declared_rules.exs`), not code in `.gatehouse.exs`: editing a row does not rewrite the gate config, and a fixture test evaluates the same file (`Gatehouse.SourceRules.Declared.findings/3`).
- D4. The step declares `tree:`: it is cheap and every row reads the whole tree, so path scoping only hides a red.

## Risks / Trade-offs

- A rows file edit selects no test by itself (it is no source); the step runs every row on every gate, which is the check that matters.
- `all: true` rows scan the test-kit paths the section excludes, as the tests they replace did.
