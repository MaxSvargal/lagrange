## Context

`Gatehouse.Readonly.run/2` checks the diff against the `readonly:` globs
and reports through `Actor.outcome/3`, which errors only for the agent.
The commit-msg hook already reads the message (it checks trailers for
the task commit shape). The pre-push hook reads the pushed refs from
stdin. `know-who-drives-the-loop` (approved, critical) adds signed person
commits (`verification/FR-1314`) and states that a trailer alone proves
nothing.

## Goals / Non-Goals

**Goals:** a guard change can enter history only with the person's
trailer, whoever typed the commit. **Non-Goals:** those of the proposal.

## Decisions

**D1. Always-protected floor.** Whatever `protected: [paths:]` says, the
check adds `.gatehouse.exs`, the file the tool hook reads its list from,
the git hooks directory `core.hooksPath` names and `.claude/hooks/**`.
A configuration that drops one cannot unprotect it.

**D2. Every actor.** The refusal does not go through `Actor.outcome/3`;
it is an error for the agent, the person and the loop alike, because the
trailer is the person's act and costs a person one line.

**D3. Two places.** commit-msg checks the staged paths and the message.
pre-push checks `git rev-list REMOTE..LOCAL` for each pushed ref, so a
commit made with hooks disabled is caught before it leaves the machine.

**D4. Signature later, by reference.** When `verification/FR-1314` is
in the tree, the trailer counts only on a commit it verifies; until then
the trailer alone.

## Risks / Trade-offs

- [A person forgets the trailer] -> the refusal names it; amend adds it.
- [A merge commit carries protected paths from a branch] -> pre-push
  checks the commits that changed the paths, not the merge.

## Reuse record

- The commit-msg and pre-push hooks: one call each.
- `Gatehouse.Readonly`'s glob matcher: reused for the paths.
- No new hook file.

## Forward review

### Related changes

- `know-who-drives-the-loop` (`verification/FR-1314`, signed person commits).
- `guard-an-agents-writes-from-the-readonly-setting` (the tool side).
- `close-the-push-guard-and-worktree-gaps` (other push guards).
- `install-git-hooks-from-gatehouse-only` (where the hooks come from).

### Options

One-way door: once main holds commits checked this way, dropping the
check would loosen a guard, which needs the owner.

### Load and time budget

One `git diff --name-only` per commit; milliseconds.

### Complexity

Linear in commits pushed.

### Resource bounds

None.

### Recursion and re-entry

None.

### Failure and degraded mode

A check that cannot read git refuses, naming the error.

### Security and tenancy

Tightens: closes the path where a non-agent commit changes the guard without the person's approval line.

### Public interface

`protected: [paths:]`; two refusal lines.

### Observability

The refusal names the commit, the paths and the missing trailer.

### Second and third step

Count trailers per week in the gate metrics.
