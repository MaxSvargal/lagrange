## Context

`Gatehouse.SourceRules.only_in/6` with `exact: true` already reports a new file that matches a rule and a seam that no longer matches (`testing/FR-053/S8`). `Gatehouse.Bookkeeping` already holds keyed ceiling rows with `ratchet: :down` (`testing/FR-930`, `verification/FR-1090`). What is missing is the row that says "this rule exists for this standard, this many seams are allowed, this is where it is explained". Without it a rule can be deleted with its seams still listed, and a ceiling can stay high after the seams are gone.

## Decisions

- **Data, not a document.** The catalogue is an Elixir file of rows, read with `Code.eval_file/1` like the seams file. A prose catalogue never fails when a standard loses its rule. Rejected: a markdown table the step parses, because the doc is for the person and the data is for the step.
- **The check lives in the `source_rules` step.** The step already loads the rule modules, evaluates the seams file and knows the names of every rule (`Gatehouse.SourceRules.names/1`). A new step would parse the same inputs again and cost a slot in a ladder that other changes keep short. Rejected: a `standards` step.
- **A gate resolves by kind.** `{:source_rule, name}` resolves when `names/1` lists it; `{:verifier, module}` when the module loads and is a Spark verifier; `{:test, path}` when the file exists under a test glob; `{:platform, step}` when `Gatehouse.Steps` lists it. Anything else is a finding. This is the only place the catalogue knows the kinds, so a new kind is one clause.
- **The ceiling is the seam count, in a keyed ceiling row.** The row key is the standard's `code`; its value is the number of seams the standard may still hold. The count is read from the seams file by the rule name the row's gate names; a standard held by a verifier or test counts the entries its `seams:` list in the catalogue row holds. The row is lowered by `--write` and raised only by `Ratchet-Raise:`.
- **Findings carry the code.** `Gatehouse.SourceRules.findings/3` already tags each finding with its rule name. The step adds `standard:` and `doc:` keys from the catalogue so the printed line reads `<file>:<line>: <rule> (<code>, see <doc>): <message>`. A rule not in the catalogue prints as before.

## Reuse record

- `Gatehouse.SourceRules` (`seam/2`, `names/1`, `findings/3`, `only_in/6` with `exact: true`): the rule, its seams and the stale-seam report. Unchanged.
- `Gatehouse.Bookkeeping` keyed kind and `ratchets:` with `ratchet: :down`: the ceiling row. Unchanged.
- `Gatehouse.Config.section/2`: the `standards:` section, as `source_rules:` is read.
- `Gatehouse.Refusal` (`priv/refusal_fixes.tsv`): the `fix:` line of a catalogue refusal, one new key per finding kind.
- Considered and rejected: `Gatehouse.Registries`, which lists named things a package declares but holds no seam or ceiling; `Gatehouse.DocRules`, which checks prose files and cannot resolve a rule.

## Enforcement

The `source_rules` step fails on a malformed row and on a seam list over its ceiling row, and `mix gatehouse.openspec.check` holds each scenario to its test.

## Risks / Trade-offs

- **A product that lists every rule becomes a long file.** The catalogue is optional per rule; a rule outside it prints without a code.
- **Two numbers to keep in step** (seam list and ceiling row). `--write` lowers the row to the list's length, so a person only ever shortens the list.

## Open Questions

- Should a row of kind `:test` count its seams at all, or always read zero? The first consumer has three such rows with no seams.
