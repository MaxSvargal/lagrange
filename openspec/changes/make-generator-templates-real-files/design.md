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
