## Context

The kit cases and `LagrangeTestKit.start/1` were built as generators a product calls with its own arguments (`testing/FR-030`, `testing/FR-920`). Every product therefore carries a data case, a conn case and a test helper whose job is to pass the same arguments. The owner asked (2026-11-29, translated, quoted in the proposal) to drop the wrappers, put the settings in the standard place, get derived and declarative tests out of the box, and measure every move of tests before and after.

## Evidence

Read on Lagrange `origin/main` ebcc9d8f7 and RESHER `main` e1aa85de, 2026-11-29.

| What | Where | Count |
|---|---|---|
| Kit data case options, all `use` arguments | `packages/lagrange_test_kit/lib/lagrange_test_kit/data_case.ex:6`, `packages/lagrange_test_kit/lib/lagrange_test_kit/data_case.ex:33` | 8 options |
| Kit conn case options, `use` arguments plus `endpoint:` | `packages/lagrange_test_kit/lib/lagrange_test_kit/conn_case.ex:16`, `packages/lagrange_test_kit/lib/lagrange_test_kit/conn_case.ex:24` | 9 options |
| Guide tells a product to write both wrappers | `packages/lagrange_test_kit/guides/migrating-a-product.md:82`, `packages/lagrange_test_kit/guides/migrating-a-product.md:130` | 2 modules |
| Config already holds kit settings | `packages/lagrange_test_kit/lib/lagrange_test_kit/ports.ex:6` (`ports:`), `packages/lagrange_test_kit_web/test_kit/lagrange/test_kit/sign_in.ex:28` (`sign_in:`) | 2 keys |
| Mocks per port made lazily | `packages/lagrange_test_kit/lib/lagrange_test_kit/ports.ex:173` | 1 |
| Generic steps `start/1` already does | `packages/lagrange_test_kit/lib/lagrange_test_kit.ex:252` (load-scaled ExUnit options, watchdog, sandbox mode, mutant loader, recorder at `packages/lagrange_test_kit/lib/lagrange_test_kit.ex:676`) | 6 |
| RESHER data case: `use` with `repo:` and five imports | `resher@e1aa85de:test/support/data_case.ex:17` | 30 lines |
| RESHER conn case: `use` with `repo:`, `endpoint:`, imports, `sign_in/2`, `company_session/1` | `resher@e1aa85de:test/support/conn_case.ex:45`, `resher@e1aa85de:test/support/conn_case.ex:75` | 66 lines |
| RESHER test files on the two cases | `git grep -lE "use (Resher.DataCase|ResherWeb.ConnCase)" -- test` | 288 + 118 = 406 |
| RESHER helper, generic part: `GIT_*` reset (`resher@e1aa85de:test/test_helper.exs:4`), timeouts and `max_cases` from `pool_size` (`resher@e1aa85de:test/test_helper.exs:41`), load scaling, watchdog, shares, recorder (`resher@e1aa85de:test/test_helper.exs:110`), mutant loader (`resher@e1aa85de:test/test_helper.exs:115`), nine `Mox.defmock` (`resher@e1aa85de:test/test_helper.exs:119`), sandbox mode | `resher@e1aa85de:test/test_helper.exs` | about 100 of 201 lines |

A UTF-8 ctype exclude, named in the brief, is not on either main; `testing/FR-1620` covers it through `probes:` if a product needs one.

Measurement sources that exist today, for D5:

| Number | Source |
|---|---|
| seconds per file | `Gatehouse.Tests.Store.record_duration/4` and `durations/2` (`packages/gatehouse/lib/gatehouse/tests/store.ex:88`, `packages/gatehouse/lib/gatehouse/tests/store.ex:144`), printed by `mix gatehouse.durations` and read by `mix gatehouse.time` |
| tests per file and per-test time | `Gatehouse.Tests.Store.record_test_durations/3` (`packages/gatehouse/lib/gatehouse/tests/store.ex:201`), written by the recorder (`packages/gatehouse/lib/gatehouse/tests/recorder.ex:1`) |
| flakes | `mix gatehouse.flake FILE --repeat N` (`packages/gatehouse/lib/mix/tasks/gatehouse.flake.ex:1`) and `Gatehouse.Tests.FlakeRate.record_runs/3` (`packages/gatehouse/lib/gatehouse/tests/flake_rate.ex:19`) |
| surviving mutants | `mix gatehouse.mutate --file PATH` (`packages/gatehouse/lib/mix/tasks/gatehouse.mutate.ex:1`), outcome `survived` (`packages/gatehouse/lib/gatehouse/mutation/cli.ex:37`) |
| assertion lines, moved or removed | `Gatehouse.SourceRules.TestIntegrity` with `integrity: [kits:]` (`packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex:27`, `./.gatehouse.exs:280`), `verification/FR-1401` |
| lines | `git diff --numstat` of the two trees |

Model routing that exists: `loop: [models: [coder: "opus", fallback: "sonnet"]]` (`packages/lagrange_loop/lib/lagrange/loop/config.ex:141`), and `coding-loop/FR-1877` of `launch-within-the-account-window` (sonnet for a mechanical plan kind, only in a short window).

Matched first: `derive-a-products-tests-from-its-declarations` and `teach-a-product-agent-the-test-kit` (drafts) and `count-an-assertion-moved-into-a-test-kit` (approved); the proposal's "Overlap" names what each keeps.

## Decisions

### D1 Config through `Application.compile_env`, the use options win

`__using__` reads `Application.compile_env(:lagrange_test_kit, LagrangeTestKit.DataCase, [])` (and `ConnCase`, which also reads the data case keys) and merges the `use` options over it. Compile time is right: the options already shape the module at compile (`@data_case`, `@endpoint`, the import list), and `compile_env` makes Mix recompile the tests when a key changes. `imports:` keeps its meaning (`true`, the default, imports the kit surface) and the new `import:` and `use:` keys list modules a test module imports or `{module, arg}` pairs it uses, so `use ResherWeb, :verified_routes` is `use: [{ResherWeb, :verified_routes}]`. An unknown key raises a `CompileError` naming it and the known keys. Rejected: a runtime `Lagrange.Config` read; the import list cannot change at run time.

### D2 `start/0` reads `start/1` options from config and adds four steps

`start()` is `start(Application.get_env(:lagrange_test_kit, LagrangeTestKit, []))`. The added steps sit in `start/1`, so every caller gets them: delete the `GIT_*` variables (the list RESHER uses) before anything runs git; `max_cases` defaults to the first repo's `pool_size` when the command line has no `--max-cases`; `shares:` defaults to `test/shares.exs` when that file exists; and each `ports:` entry gets its Mox mock (the existing `mock!/2`, called eagerly). `exclude:` of the product (RESHER's `:browser`, `:measurement`) is an `exunit:` option already. Host programs a tag needs are the existing `probes:`. A product step that is not generic, such as RESHER's Chrome gate or its committed-row sweep, stays in `after:` or in the helper after `start()`.

### D3 Derived suites mounted by `start/0`

After ExUnit starts and before it runs, `start/0` compiles one test module per domain of `config :APP, ash_domains:` that `use`s the derived suites of `derive-a-products-tests-from-its-declarations` (`Lagrange.Examples.Domain`, `Matrix`, `LagrangeTestKit.Laws`, and `Routes` when a conn case endpoint is configured). The product module is `config :lagrange_test_kit, product:`, else the default of `verification/FR-1233`. A domain a compiled test module already covers (a subject key it holds, `verification/FR-010`) is skipped, so a hand file and the mounted one never both run. `derived: false` mounts none.

### D4 The fold rule and its report

A helper moves into a kit when (a) the platform can derive it from declarations the product has, or (b) two or more test files repeat it: calls of one `test/support` function from two or more test files, or the same normalized body (AST with names and literals blanked) in two or more files. `mix lagrange_test_kit.fold` prints each candidate with its files and, when a kit function has the same normalized body, its name. The move is then a diff `count-an-assertion-moved-into-a-test-kit` counts as moved. The rule line goes into the kit's usage rules ending `(check: mix lagrange_test_kit.fold)`.

### D5 The migration report composes existing sources

`mix gatehouse.migration_report --base REF [--files GLOB]` runs, on the check host, the changed test files three times on each tree with the recorder on (through `mix gatehouse.flake --repeat 3` with `--load 0`), reads seconds and test counts from the durations store, assertion lines from `TestIntegrity`, lines from `git diff --numstat`, and runs `mix gatehouse.mutate --file` on the modules the files cover where `mutation:` configures the module. Seconds are the median of the three runs per tree; slower means the tip median above 1.05 times the base median. The report writes `migration.report` (Markdown table, per file and total) and exits 1 naming each file that is slower, flaky in any run, or lets more mutants survive. A change whose `.openspec.yaml` carries `migration: tests` is refused by the land train unless a green report for the tip tree is attached to its last commit as a `Migration-Report:` trailer naming the report's hash.

### D6 `{tier: mechanical}` and `models: [mechanical:]`

The task marker joins the existing `{after:}`, `{tokens:}` and `{no-behavior:}` markers. `models:` gets a `mechanical:` role, default `"sonnet"`. A marked task launches on it. After two failed checks it goes on the coder model, and the launch record names the model each time. `coding-loop/FR-1877` is unchanged.

## Risks

- Five percent on a shared CI host is close to noise. The median of three runs per tree and the load factor of `LagrangeTestKit.Load` keep it usable; a file under one second is judged on the total only.
- Mounted derived suites can lengthen a run. `verification/FR-1239` keeps them in the gate's budget, and `derived: false` is the escape.
- A mechanical task can need a rerun on sonnet; the launch record counts it.
