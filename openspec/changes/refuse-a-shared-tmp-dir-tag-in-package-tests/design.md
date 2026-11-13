## Context

See proposal.md, Why. `Gatehouse.SourceRules.TestHygiene` already scans test
files for hygiene faults; the new check is one more pattern in it.

## Decisions

- **D1. Match the tag line, not the module.** A line of `@tag`, `@moduletag` or
  `@describetag` followed by the atom `:tmp_dir` and nothing else. The keyword
  form `tmp_dir: value` and `tmp_dir: true` never match. Alternative: an AST
  check. Rejected: the line pattern is exact for these forms.
- **D2. A down ratchet.** The count is a row in the ratchet file with
  `ratchet: :down`, as for the other counted faults; the rule fails when the
  count rises and `mix fix` lowers the row when it falls.
- **D3. Migration is one mechanical edit** (`sed` on the tag line), checked by
  the two-seed run of the repro in the Why for the files the repro names.

## Risks

A test using `tmp_dir` in the context without a leaf path under the run
directory (for example, one that asserts the folder's exact path) breaks; the
suite shows it, and such a test is the one to read.
