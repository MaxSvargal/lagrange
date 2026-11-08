## Context

`Gatehouse.Gates.tree_hash/1` hashes the working tree (tracked and untracked,
not ignored) through a copy of the index. The verdict record keys verdicts by
tree, and `git add -A` then a commit builds that same tree.

## Decisions

- **D1. Reuse the verdict record, not a new ledger.** The worker and
  `background-gate.sh` already skip a tree holding a verdict; a green
  precommit writes the row they read. Alternative: a `_build/precommit.passed`
  row per commit (rejected: it is keyed by commit, and a commit does not exist
  before the hook runs).
- **D2. Record only if the tree is unchanged by the run.** `tree_hash/1` is
  taken before and after; a step that writes a file leaves no verdict.
- **D3. A green verdict stands only while no tracked file differs from the
  index.** Any doubt runs the gate. A red verdict keeps its earlier meaning.
- **D4. The verdict skips the post-commit run; the PreToolUse guards
  (`readonly`, `test_integrity`) still run.**

## Risks / Trade-offs

- An untracked file left out of the commit changes the commit's tree, so the
  gate runs: safe, not fast.

## Open Questions

None.
