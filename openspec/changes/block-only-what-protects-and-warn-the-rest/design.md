## Context

Owner, 2026-12-18: Cyrillic is not blocked in specs and docs; code is preferably English but never blocked; blockers move to warnings, notices or automation, and what is useless goes. The orchestrator took the recommendation under grant 13.

## Evidence

- The `events` store on 178, last 3 days to 2026-12-18: about 90 `refused_start` on changes no longer in the tree ("Unknown item"), 23 `land_red` (15 only "conflicting files: .../tasks.md"), 18 red `finish_gate` on precommit, 201 `task_gate_dropped`.
- The catch ledger `.git/gatehouse/ledger.tsv` of the 178 checkout, 2026-12-11 to 2026-12-18: 109, 218, 80, 314, 81, 0, 243 and 230 failed step rows per day; the largest keys `citations` 248, `forward review` 196, `openspec.status.check` 167, `openspec.ids.check` 162, `metric line` 100, `consumers` 82, `proposed contract` 82, `bookkeeping.debt` 63.
- `mix gatehouse.report --friction` in RESHER: `ResherGates.LoopGates.steps/1 is undefined` from `Gatehouse.Gates.steps/2`.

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

## Forward review

### Related changes

- `keep-repository-text-in-english` (`verification/FR-1040`, `FR-1041`): its `:forbid` and `:allow` keep their meaning; the scoped form is added beside them.
- `refuse-cyrillic-in-commit-messages-on-every-landing-path` and `let-a-mirror-follow-the-products-cyrillic-choice` (`verification/FR-1424`, `FR-1426`, `deployment/FR-604`): messages are now judged only under `:forbid`.
- `end-every-gate-warning` (`verification/FR-1176`): warn-class steps take its `:report` form.

### Options

Two-way door: setting `text: [cyrillic: :forbid]` and restoring the dates in `@warns` brings every refusal back.

### Load and time budget

The text step reads only the code paths under `[code: :warn]`. The friction report runs one `git diff --name-only` per refusal of the last 14 days, on demand only.

### Complexity

One clause in `Gatehouse.Text`, one setting read in `Gatehouse.MessageCheck`, one table in `Gatehouse.Friction`, one clause in `Lagrange.Loop.Refusals` and one function in the runner.

### Resource bounds

The friction table reads the catch ledger's rows of 14 days; the runner's withdrawal reads the gone changes' waiting runs and open items by a filtered query.

### Recursion and re-entry

None. A second refused start of a gone change finds nothing open and withdraws nothing.

### Failure and degraded mode

A git diff that fails counts the refusal as no real catch. A base the runner cannot read counts the change as gone only when its tree is absent.

### Security and tenancy

n/a: no tenant data, credential or permission is read or written; security and tenant checks stay in the block class.

### Public interface

`Gatehouse.MessageCheck.text/2` takes the checkout; `text/1` keeps working on the current directory.

### Observability

Warnings print in the gate run and are `warned` rows of the catch ledger; the friction report lists them per check.

### Second and third step

Give `citations`, `forward review` and `metric line` advisory findings (606 of 1275 failed rows in the last 7 days); merge `tasks.md` conflicts at landing; retire steps with no real catch after 14 days of the report.
