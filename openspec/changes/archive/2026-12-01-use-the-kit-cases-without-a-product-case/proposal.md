## Why

Owner direction of 2026-11-29 (translated): "Do we need any wrappers at all? Why not use the test kit directly and automate the settings in the standard place for the platform and Elixir? I expect derived tests and declarative tests to work out of the box. We keep improving the kit by folding generic things and boilerplate from real tests into it, where optimal."

Owner direction of 2026-11-29, later the same day (translated): "Move tests to sonnet models to save. I need metrics before and after. New tests must be more compact and above all faster, or on the same level of performance and reliability of checks."

Today a product cannot use the kit cases as they ship. `LagrangeTestKit.DataCase` and `LagrangeTestKit.ConnCase` are case generators: every option (`repo:`, `endpoint:`, `keep_tables:`, `prepare:`, `bind:`, `context:`, `imports:`) is an argument of `use` (`packages/lagrange_test_kit/lib/lagrange_test_kit/data_case.ex:6`, `packages/lagrange_test_kit/lib/lagrange_test_kit/data_case.ex:25`, `packages/lagrange_test_kit/lib/lagrange_test_kit/conn_case.ex:16`). So each product writes a wrapper module only to hold them, and the kit's own migration guide tells it to (`packages/lagrange_test_kit/guides/migrating-a-product.md:82`, `packages/lagrange_test_kit/guides/migrating-a-product.md:130`). RESHER's two wrappers, used by 406 test files, hold nothing but those options, five imports and two sign-in helpers (design.md, Evidence).

The generic test setup is the same story. `LagrangeTestKit.start/1` already does most of it (load-scaled timeouts, the recorder, the mutant loader, the watchdog, the sandbox mode: `packages/lagrange_test_kit/lib/lagrange_test_kit.ex:252`), but only from its arguments, and a product that starts ExUnit itself repeats it by hand: RESHER's `test/test_helper.exs` is 201 lines, of which about 100 are generic (design.md, Evidence). The kit already reads declared ports from config (`packages/lagrange_test_kit/lib/lagrange_test_kit/ports.ex:6`) and makes a Mox mock per port lazily (`packages/lagrange_test_kit/lib/lagrange_test_kit/ports.ex:173`), yet RESHER defines nine mocks by hand in its helper. The kit's web half already takes its sign-in from `config :lagrange_test_kit_web, sign_in:` (`packages/lagrange_test_kit_web/test_kit/lagrange/test_kit/sign_in.ex:28`): config is the place the kit already uses, just not for the cases.

The derived suites of `derive-a-products-tests-from-its-declarations` (draft) still need a product file: a test module that `use`s each suite and a product module of callbacks (`verification/FR-1233`). "Out of the box" means a product with declarations and no such file gets them under plain `mix test`.

Nothing measures a move of tests onto the kit. A move can make a file slower, flakier or blind to a mutant, and today only the line count of `test_integrity` notices anything.

## What Changes

- **The kit cases read their options from config (`testing/FR-1619`).** `use LagrangeTestKit.DataCase` and `use LagrangeTestKit.ConnCase` with no options take `repo:`, `endpoint:`, `keep_tables:`, `prepare:`, `bind:`, `context:`, `scope:` and the extra `import:` and `use:` of a test module from `config :lagrange_test_kit, LagrangeTestKit.DataCase, ...` (and `ConnCase`) in `config/test.exs`, read with `Application.compile_env/3`, the standard Elixir place. An option given to `use` wins over the config key. An unknown key fails the compile naming it. A product wrapper still works and is no longer needed.
- **One `LagrangeTestKit.start()` does the generic setup (`testing/FR-1620`).** With no arguments it reads every `start/1` option from `config :lagrange_test_kit, LagrangeTestKit, ...`, and adds the steps products write by hand today: the `GIT_*` variables of a hook removed from the test VM, `max_cases` from the configured repo's `pool_size` unless `--max-cases` is given, tags of missing host programs excluded and named through the existing `probes:`, the shares of `test/shares.exs` when present, and one Mox mock per port the config declares, made before the first test.
- **Derived suites run with no product file (`testing/FR-1621`).** When the config names no `derived: false`, `start()` defines the derived suites of `derive-a-products-tests-from-its-declarations` for each domain of the product's `ash_domains`, with the platform's default product module of `verification/FR-1233` or the one `config :lagrange_test_kit, product:` names. A domain that a hand-written test module already runs a suite over is not run twice.
- **A rule for folding boilerplate into the kit (`testing/FR-1622`).** A helper moves into a kit when the platform can derive it from declarations, or when two or more test files repeat it. `mix lagrange_test_kit.fold` lists the candidates of a product's `test/support` and test files. The move itself is counted by `verification/FR-1401` (`count-an-assertion-moved-into-a-test-kit`), so an assertion moved into `test_kit/` is not a removed one.
- **A test migration is measured before and after and lands only when it is no worse (`testing/FR-1623`).** `mix gatehouse.migration_report --base REF` reports, per file and in total, base against tip: lines, tests, assertion lines, seconds on the CI host, flakes over three runs, and surviving mutants where the platform mutates the module. It adds no counter of its own: each number comes from a Gatehouse source that exists (design.md, D5). A file slower by more than 5 percent, flaky in any of the three runs, or letting more mutants survive fails the report, and a change whose `.openspec.yaml` says `migration: tests` does not land on a failed report.
- **Mechanical tasks run on the sonnet tier (`coding-loop/FR-1952`).** A task marked `{tier: mechanical}` launches on `loop: [models: [mechanical:]]`, by default `"sonnet"`, whatever the account window. A mechanical task whose check fails twice goes on on the coder model. This widens `coding-loop/FR-1877` of `launch-within-the-account-window`, which takes sonnet only when the window is short and only by plan kind.

## Overlap with other changes

- `derive-a-products-tests-from-its-declarations` (draft): owns the derived suites, the product module (`verification/FR-1233`), `LagrangeTestKit.Scope` and the `scope:` of the data case (`testing/FR-1266`), and the laws call (`testing/FR-1264`). This change adds no suite and no scope logic: it only feeds `scope:` and `product:` from config and mounts the suites from `start()`. It builds after that draft.
- `teach-a-product-agent-the-test-kit` (draft): owns the skill and the `kit_usage_rules` rule (`testing/FR-1567`). This change names its new config keys, `start/0` and the two mix tasks in the kit's usage rules, which that rule then checks; it adds no rule of its own.
- `count-an-assertion-moved-into-a-test-kit` (approved, built: `./.gatehouse.exs:280`): the fold rule and the report read its counting instead of counting again.
- `launch-within-the-account-window` (approved): `coding-loop/FR-1877` stays as it is for short windows; `coding-loop/FR-1952` adds the explicit marker.
- `testing/FR-030` (the product's data case is a declaration) and `testing/FR-920` (one start call): still true; a product that keeps a wrapper is unchanged.

## Non-Goals

- New derived suites, a new product module callback, or a scope helper: `derive-a-products-tests-from-its-declarations`.
- Moving any product's tests. RESHER does that in its own change on the kit.
- A new duration, flake or mutation store: the report reads the existing ones.
- Removing the `use` options: a framework package's own suites keep passing them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `test-kit`: `testing/FR-1619` to `testing/FR-1623`.
- `coding-loop`: `coding-loop/FR-1952`.

## Consumers

- Lagrange: `packages/lagrange_test_kit/test/test_helper.exs` and the helpers of the other kit packages start ExUnit through `LagrangeTestKit.start/1` with arguments; each moves its fixed arguments to its `config/test.exs`, and `packages/lagrange_test_kit/guides/migrating-a-product.md` loses its wrapper step.
- RESHER: `resher@e1aa85de:test/support/data_case.ex` and `resher@e1aa85de:test/support/conn_case.ex` (406 test files) and the generic part of `resher@e1aa85de:test/test_helper.exs`; its change 241 `use-the-lagrange-kit-cases-directly` deletes both cases and shrinks the helper to `LagrangeTestKit.start()`.

Cost: config reading in two `__using__` macros, one zero-argument `start/0`, two mix tasks that read existing stores, one loop marker.
Escape hatch: every `use` and `start/1` option still wins over the config, a product wrapper still works, `derived: false` turns the mounted suites off, and a task without `{tier: mechanical}` launches as today.

## Impact

- Apps: `lagrange_test_kit` (`LagrangeTestKit.DataCase`, `LagrangeTestKit.ConnCase`, `LagrangeTestKit`, `mix lagrange_test_kit.fold`, usage rules, guide), `gatehouse` (`mix gatehouse.migration_report`), `gatehouse_openspec` (the `migration: tests` hold in `Gatehouse.OpenSpec.Land.Train`), `lagrange_loop` (the `{tier: mechanical}` marker and `models: [mechanical:]`).
- A product's `config/test.exs` gains one `config :lagrange_test_kit` block; nothing changes for a product that adds none.
