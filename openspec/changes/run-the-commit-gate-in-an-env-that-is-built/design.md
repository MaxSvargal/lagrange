## Context

See proposal.md, Why. The hook unsets `MIX_ENV` so a committer's shell cannot steer the gate; with no env, `gatehouse.run` falls to `:dev`, because only the `precommit` alias names `:test` in `preferred_envs`.

## Decisions

- **D1. Set the env in the hook, not in each project's `mix.exs`.** The hook is the one place every product's commit gate passes through; a `preferred_envs` entry would have to be added to each project.
- **D2. Fixed `test`, not a probe of `_build/`.** The gate's steps are written for `:test`; picking the env by which build exists would make the verdict depend on the worktree's history.

## Forward review

### Related changes

- `testing/FR-1344` (the commit gate's verdict): unchanged; only its env.
- `testing/FR-1109` (`lane.new` clones `_build/`): unchanged.

### Options

Two-way door: one line in the hook.

### Load and time budget

Less than today on a test-only worktree: no dev compile.

### Complexity

One line.

### Resource bounds

A worktree no longer grows a `_build/dev` from the hook.

### Recursion and re-entry

n/a: the hook runs once per commit.

### Failure and degraded mode

A worktree without `_build/test` compiles test, as `mix precommit` would.

### Security and tenancy

None: the committer's env is still not passed on.

### Public interface

None: the hook's behaviour for a test-built tree.

### Observability

The gate log names the env as today.

### Second and third step

Let `mix gatehouse.install` warn when a project's `precommit` alias prefers an env other than `test`.
