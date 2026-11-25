## Why

The lane building `check-source-rules-per-changed-blob` stopped before its
first task (`openspec/changes/check-source-rules-per-changed-blob/tasks.md`,
"Blocked, 2026-11-26"). Its cold `prepush` (`gates/FR-073`) contradicts the
step key reuse of `testing/FR-1345` and the per-package skips of
`testing/FR-1125`, `testing/FR-1289`, `testing/FR-1290` and
`testing/FR-1426/S3`, all built. Its per-blob key (`gates/FR-071`) cannot
give a cold run's verdict for `prompt_names`, `tree_guards` and the
`source_rules` rules that read the whole tree (see `## Evidence` in
`design.md`).

Approved by the operator on 2026-11-25 ("apply all the optimizations",
answering the tests-research-1126 findings; the lane's recommended
option (a)).

## What Changes

- **Only rules that judge one file alone are cached per blob
  (`gates/FR-071`).** Each `source_rules` rule declares whether it judges a
  file alone. Those rules key each file's verdict by (blob sha, rule set
  hash, tool version) in the git common dir; the other rules,
  `prompt_names` and `tree_guards` keep their present step keys.
- **The cold oracle is `mix prepush --all` (`gates/FR-073`).** `prepush`
  keeps reusing held passes. `mix prepush --all` runs every step without
  the cache, and a key that held a pass for a tree that is red cold is
  dropped and named as a key defect, as `key_miss/3` in
  `Gatehouse.Gates` already does.

## Non-Goals

- `gates/FR-072`, which is built as written.
- Which runs use `--all`; that stays where `testing/FR-1125` puts it.

## Impact

`packages/gatehouse` (`Gatehouse.SourceRules`, `Gatehouse.Gates`).
