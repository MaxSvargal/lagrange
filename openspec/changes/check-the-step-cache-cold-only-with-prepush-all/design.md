## Evidence

From the blocked lane on dev1 (commit cb7a4966bf, 2026-11-26):

- `Gatehouse.PromptNames.check/2` judges a line by whether the task or
  path it names exists, so deleting the named file changes the verdict
  of an unchanged file; a blob key cannot hold that verdict.
- `source_rules` rules are `check: (root -> findings)` with no per-file
  form, so only rules that declare a per-file form can be keyed per blob.
- A cold `prepush` would put about 25 package compiles and 23 gettext
  extracts back on every push that the built skips avoid.

## Decisions

- `mix prepush --all` already re-runs held passes and records a key
  defect through `key_miss/3`; naming it as the cold oracle keeps the
  stale-cache guard without a second mechanism.
