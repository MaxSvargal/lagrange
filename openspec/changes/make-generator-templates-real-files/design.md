## Context

`sources.ex` has 14 real defs, 18 `~S'''` blocks and 64 heredocs opening `defmodule MyApp`. `priv/templates` holds 37 files: kernel's starter has 25 eex through `EEx.eval_file` (`platform_starter.ex:41`), and `lagrange_gen/priv/base` has 20 through `EEx.compile_file` (`base.ex:40`). `LagrangeApp.Naming.spell` (`naming.ex:136`) replaces `MyApp` and `my_app`, called at `accounts.ex:353`. `Ops.Starter.check` (`starter.ex:39`, `gates/runs.ex:93`, `platform/FR-076`) covers the starter only. Generator tests parse some output (`lagrange_gen_test.exs:320`, `record_pages_test.exs:110`). Formatter inputs cover only `lib` and `test`.

## Goals / Non-Goals

**Goals:** an edit to a template gets the tools every other edit gets.

**Non-Goals:** a template language. `spell` is the language.

## Decisions

### D1. Plain Elixir, spelled

Most substitutions are names, so plain `.ex` under `priv/templates` works unchanged with `spell`. The 12 of 166 substitutions in payments that aren't names become spelled placeholders such as `MY_APP_VALUE`. Rejected: EEx everywhere, since an eex file parses only after evaluation, as `repo.ex.eex` shows. Existing EEx stays where a branch needs it, and gets a parse check after rendering with default assigns.

### D2. Branches

Large differences use variant files such as `accounts_organizations.ex`. Small ones use marked line comments that the generator strips. Whether a template compiles against stub modules is unverified, so every template gets a parse check, and compile checks come through the generated starter.

### D3. Enforcement

| Rule | Mechanism |
|---|---|
| No module heredocs | Source rule, with today's files on a dated list until each moves |
| Templates parse | `FR-098/S2`, walking `priv/templates` |
| Formatted | `.formatter.exs` inputs |
| Same output | Golden files recorded by task 1.1 |

### D4. Goldens and the parse check

One text file holds a run's whole output, by path, so no recorded module or test is compiled, formatted or run. `Gatehouse.Tests.Golden` compares and records them, because lagrange_gen, payments, ai and kernel each need it and all four take gatehouse in test. The goldens live with the package that owns the generator, since ops cannot reach those packages. Their tests are `closure: :tree`, because a change under `priv` is outside a test's closure.

A raw parse of the 49 Elixir templates fails on 38, all eex, `repo.ex.eex` among them. Rendered, all 38 parse. So the check renders eex with default assigns, per D1, and the task's oracle reads "a raw parse names `repo.ex.eex`": the file was never wrong, only unparseable before rendering. It becomes a plain file in task 2.3.

`priv/base` is walked with `priv/templates`, and keeps its directory, since the verification spec and its readers name it.

### D5. Reading a template

`LagrangeGen.Template.read(app, path, flags)` reads `priv/templates` at run time, the way kernel's starter does, and settles `# template: if flag?` blocks. Variant files were not needed: every difference between two branches fit a block, and a block keeps the two side by side.

The zero-argument `Sources` functions are gone, not wrapped. `Subscriptions.Sources` went with them. What remains in a `Sources` module fills a placeholder or adds a fragment to a file already there, such as a route.

The AI installers and `Entitlements` moved too, by the same codemod, though the tasks name only `sources.ex` and payments. They held heredocs opening `defmodule MyApp`, and moving them leaves the rule of D3 no dated list to keep.

`mix igniter.install lagrange_payments@path:...` fails inside Igniter 0.8.5 before any installer runs: `Igniter.Util.Info.add_deps` writes a path dependency it cannot parse. So task 2.2 ran `mix lagrange_payments.install --yes` and `mix lagrange_ai.install.chat --yes` in a real project with the dependency declared, the task `igniter.install` composes.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `LagrangeApp.Naming.spell` | Adopted. |
| `Mix.Generator.create_file` | Adopted. |
| `Ops.Starter.check` | Kept for the starter. |
| Igniter | Kept for edits to existing files. |
| `EEx` | Kept only where a branch needs it. |

## Risks / Trade-offs

- [Output changes subtly] → Golden files catch it.
- [The formatter reformats a template, and output changes] → Golden files catch that too. A format change gets its own commit.
- [A `priv` file gets compiled by accident] → `priv` is not in `elixirc_paths`.

## Migration Plan

File by file. Rollback is a revert.

## Open Questions

None that change what gets built.

### D6. Files without a branch are plain

An eex file with no `<% if %>` became a plain file spelled with `MyApp`, `my_app` and a `MY_APP_` placeholder for each value a name cannot carry: 46 files across `priv/base`, the starter and the extension. Seven base files still branch and stay eex. `priv/base/.gatehouse.exs` lost its suffix, so `verification/FR-066/S2` names the new path.

A deps or function placeholder is replaced with its indent and following blank line, so its form survives the formatter: `      MY_APP_DEPS` in a list, and `  MY_APP_LAGRANGE` between two functions.

`repo.ex.eex` needed no fix of its own. It failed the raw parse only for its `<%= %>`, and as a plain file it parses.

### D7. Formatting the templates

The formatter reads templates through three root `subdirectories`: `packages/*/priv/templates`, each with its own `.formatter.exs` importing the Ash, Ecto and Phoenix DSLs, and `packages/lagrange_gen/priv/base`, whose `.formatter.exs` is the one a generated app gets. Package inputs would not do it. Igniter evaluates the `.formatter.exs` of the project it runs in, so a package importing a DSL it does not depend on fails its own installer tests.

Formatting changed 44 templates and re-recorded the goldens. Each recorded path's AST equals the recording before the format, so the output differs only in whitespace.
