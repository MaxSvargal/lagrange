## Context

The verdict store (`gatehouse/verdicts.jsonl` in the common git dir)
holds `openspec.check` verdicts keyed by the working-tree hash
(`testing/FR-1172`). `mix gatehouse.passed prepush HEAD` already answers
from the store without running a suite. The pre-push hook reads the
pushed refs from stdin, then either looks up trunk verdicts or execs
`mix openspec.check`.

## Goals / Non-Goals

**Goals:** a pushed tree that passed is not checked again; a bare
failure costs one automatic retry, not a person's push.
**Non-Goals:** those of the proposal.

## Decisions

**D1. Key by the commit's tree object.** For a pushed sha the hook
reads `git rev-parse SHA^{tree}`; `Gatehouse.Gates.tree_hash/1` of a
clean checkout of that commit is the same hash, so verdicts written by a
lane's own check match. A green verdict needs the same check build; the
fork commit and actor of FR-1172 are not required here, because the
pushed content is identical and the actor rule guards approvals, which a
non-trunk push does not grant.

**D2. One lookup task.** `mix gatehouse.passed openspec.check SHA...`
prints one line per sha, `passed on tree T (verdict TIME)` or `no green
verdict for tree T`, and exits 0 only when every sha has one. The hook
runs the check only when it exits non-zero.

**D3. A bare failure is one with no finding line.** The check prints
findings under a `failed:` header as indented `path: text` lines. A run
that exits non-zero with none of those lines (killed, timed out,
compile lock) is rerun once after printing
`pre-push: openspec.check exited N with no finding; retrying once`.

## Risks / Trade-offs

- [A stale check build passes] -> the build hash is part of the key.
- [A retry hides a real crash] -> one retry only; the second exit is
  printed with the first.

## Reuse record

- Verdict store and `Gatehouse.Gates.tree_hash/1`: reused.
- `mix gatehouse.passed`: extended with the `openspec.check` gate.
- No new store, no new hook.

## Forward review

### Related changes

- `record-one-verdict-per-tree` (trunk path, `gates/FR-048` to `FR-051`).
- `skip-a-precommit-the-tree-already-passed` (same idea for precommit).
- `rerun-only-load-sensitive-steps-on-overload` (gate reruns, not the hook).

### Options

Two-way door: a hook branch and a lookup option.
Rejected: run the check in a throwaway worktree of each pushed head (costs what the skip saves).

### Load and time budget

A lookup reads one JSONL file: under a second.

### Complexity

Linear in the verdict file, as `gatehouse.passed` today.

### Resource bounds

At most two check runs per push.

### Recursion and re-entry

None.

### Failure and degraded mode

An unreadable store means no verdict: the check runs as today.

### Security and tenancy

n/a: reads the local verdict store; grants nothing.

### Public interface

`mix gatehouse.passed openspec.check SHA...`; two hook lines.

### Observability

The skip and retry lines name the tree and the exits.

### Second and third step

The same lookup can serve the trunk path once `record-one-verdict-per-tree` lands.
