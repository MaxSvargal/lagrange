## Why

The `pre-commit` hook (`packages/gatehouse/priv/githooks/pre-commit:129`)
runs the `precommit` steps only for an actor
(`GATEHOUSE_ACTOR` of `agent`, `runner` or `orchestrator`); a person's
commit runs no step (`testing/FR-1344/S5`). A person's commit therefore
reaches the push gate unchecked, and a finding a five-second step would
have named costs a full server prepush.

## Evidence

- Axonn commit `c18087c5e` (2026-12-02, a person's commit with no actor)
  added two modules with `use Boundary, check: [in: false, out: false]`.
  The `boundary_opt_outs` precommit step names this, yet the commit ran
  no step; the 217 server prepush found it in `ops-rlast` after about 67
  minutes (Axonn `ops/test/boundary_opt_outs_test.exs`, line 139).
- The operator, 2026-12-02 (translated): "Yes. Fix errors without asking
  me, automatically." in answer to "Add mix precommit to the git
  pre-commit hook for all commits?".

## What Changes

- The `pre-commit` hook runs the `precommit` steps on the staged tree for
  every commit, a person's included, and a red verdict refuses the commit
  as it does an actor's. The verdict record keeps reuse cheap: a tree that
  already holds a green verdict passes at once.
- For a person, a run that cannot judge the tree (an `environment` end, a
  timeout, a signal, no verdict recorded) does not refuse the commit: the
  hook prints the cause and the log path and lets the commit through, so
  a machine fault never blocks a person's work. The push gate still
  judges the tree. An actor's commit keeps refusing such a run.
- `testing/FR-1344` is modified accordingly.

## Impact

- `packages/gatehouse/priv/githooks/pre-commit`.
- `packages/gatehouse/test/gatehouse/githooks_commit_gate_tree_test.exs`.
- Products take the hook with their next Lagrange pin bump.
