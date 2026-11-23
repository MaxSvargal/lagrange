## Context

The step cache key of a step without declared `paths:` is the whole tree. The six steps above are pure functions of file content, the rule set and the tool version, so a per-blob key is sound for them.

## Decisions

- The key is (blob sha, rule set hash, tool version). The rule set hash covers every rule module and configuration the step reads, so a changed rule invalidates all entries of that step.
- Whole-tree rules declare the file globs they read; the key is the hash of the blobs under those globs.
- The cache lives in the git common dir so a fresh worktree starts warm. Entries are append-only and pruned by age.
- `prepush` runs cold. A warm verdict that differs from a cold one is a defect of the key and is recorded as such.

## Risks

A key that omits an input gives a wrong green until the next cold run. The acceptance replay of 50 lane trees compares warm to cold verdicts before the cache is turned on by default.
