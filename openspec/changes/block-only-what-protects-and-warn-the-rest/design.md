## Context

Owner, 2026-12-18: Cyrillic is not blocked in specs and docs; code is preferably English but never blocked; blockers move to warnings, notices or automation, and what is useless goes. The orchestrator took the recommendation under grant 13.

## Decisions

- D1. The scoped form `text: [cyrillic: [code: :warn]]` keeps `:forbid` and `:allow` as they are, so a product's setting keeps its meaning. The code paths are fixed (`Gatehouse.Text.code_globs/0`); no product asked for its own.
- D2. A commit message is judged only under `:forbid`. The mirror keeps its narrow, fail-closed reading of the tip and adds a scoped list to what it does not judge; a tip with no setting is still judged there.
- D3. "Minutes lost" is the gate time of the red runs; "real catch" is a refusal whose next pass of the same step sits on a head that changed a code path. Both read the catch ledger alone, over 14 days.
- D4. A gone change is a change absent from the base tree at the refused start. Its waiting runs are withdrawn and its open items closed; the watch holds it with no retry while it stays absent.
- D5. Warn-class steps take `warns: :report`, the framework default for `complexity`. Block-class steps and `source_rules` (which carries `test_integrity` and the Ash-way rules) keep their dates.

## Register

One row per refusing check. Class: block (refuses), autofix (a tool fixes it, then it passes), warn (printed and recorded, never refuses), remove.

| Check | Class | Reason |
|---|---|---|
| compile, `ash_codegen`, `doctests`, `dsl_examples` | block | the tree does not build or its declarations drift from the database |
| package suites, `affected`, `test_integrity` (in `source_rules`) | block | tests of touched code; lost work |
| `source_rules` | block | tenant isolation, money and posted-document rules, the Ash way |
| `sobelow`, `deps_own`, secrets scan | block | security, secrets |
| `readonly`, `alias_check`, `shebang_mode` | block | protected paths and lost work |
| `messages` under `:forbid` | block | the product chose to refuse |
| `format`, `registries`, generated files | autofix | `mix fix` and the generators repair them; a warning only when no fix applies |
| `tasks.md` merge conflicts at landing | autofix | keep both sides; open: the land queue's rebase does not merge them yet |
| task-record lines, Unicode dashes in prose | autofix | a recorder or `mix fix` writes them; open where none can |
| `text` (Cyrillic in code) | warn | owner 2026-12-18 |
| `complexity`, `docs.rules`, `spec bytes`, `time_budget` | warn | size, complexity, comment and time budgets |
| `bookkeeping.debt` | warn | debt markers |
| `package_surface` | warn | old names |
| `prompt_names`, `deprecations`, `layers`, `rule_tests`, `consumers`, `person files`, `scr status`, `change folder` | warn | advisory ratchets and citation style |
| `package_tests` | warn after 2026-12-31 review | a ratchet with an owner and an end already |
| none yet | remove | needs 14 days of the friction report's real catches (`verification/FR-9191`) before a step is retired |

## Risks

- A warn-class finding no longer stops a lane; the digest and the friction report are where it is seen.
