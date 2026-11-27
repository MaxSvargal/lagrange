## Context

`coding-loop/FR-055` chose to keep priority in git and to send its commit
through the product's hooks, so that a guard on metadata is never skipped
(`openspec/changes/start-a-loop-when-a-change-is-approved/design.md`, "The
orchestrator sets priority, in git"). Since then `testing/FR-1344` made the
commit itself the gate for an actor: the hook runs the product's whole
precommit on the staged tree
(`packages/gatehouse/priv/githooks/pre-commit:129-142`). The two together make
a one-line metadata commit cost a full product precommit.

## Evidence

MEASURED 2026-11-23, read only on 130.17.17.61 as `dev2` (group `resher`):
- `/home/dev1/loops/resher/.git/config`: `core.hookspath
  deps/lagrange/packages/gatehouse/priv/githooks`.
- `/home/dev1/loops/resher/.git/gatehouse-commit.log` (3287 lines, written
  2026-11-23 00:59 MSK): line 1 `precommit: the working tree is not the staged
  tree; judging the staged tree in the shadow worktree
  /tmp/gatehouse-commit-95382337c1f5`; steps `readonly`, `test_integrity`,
  `precommit`; lines 590, 631, 709, 882, 924 `ExUnit.TimeoutError ... after
  180000ms`; line 3185 `Finished in 1958.7 seconds`; line 3238 `precommit
  FAILED 8060.9`; line 3287 `precommit failed on the staged tree`.

REPORTED 2026-11-23 by the orchestrator: that run was the gate of a
`mix lagrange.loop priority` commit. The log file is rewritten by each
commit, so only the last run is kept.

## Goals / Non-Goals

Goals: a priority commit costs seconds and still passes through the hook and
a metadata check. Non-goals: the served command, other actors, and other
commands (see the proposal).

## Decisions

### D1. Classify by the tree, not by a flag (`coding-loop/FR-791`)

The gate compares the staged tree with HEAD's tree (`git diff-tree`), so no
caller can claim "loop state" for a tree that is not. Only `.openspec.yaml`
files of open changes qualify, and in them only `priority`, `hold` and
`hold_by`, read through `Gatehouse.OpenSpec.Metadata` on both sides.
Alternative: an environment variable set by `priority.ex` (rejected: any
process could set it).

### D2. Only the orchestrator (`coding-loop/FR-791`)

A person's commit runs no gate today; an agent or runner never sets a
priority (`packages/lagrange_loop/lib/lagrange/loop/priority.ex:30-32`), so a
priority-only tree from them is unusual and keeps the full gate.

### D3. Record a green verdict with a reason (`coding-loop/FR-791`)

The verdict lets later gates on the same tree pass at once, as any green
does, and its reason tells a reader why no step ran.

### D4. A product switch (`coding-loop/FR-791`)

`gates: [loop_state_commits: :full]` restores today's behaviour for a
product that wants its whole gate on every commit.

## Risks / Trade-offs

- A product step that reads `priority:` would not run. No step on `main`
  reads it; the watch is the only reader (`coding-loop/FR-016`).
- The verdict on the tree can later meet a prepush, which judges the whole
  diff from the base anyway.

## Forward review

### Related changes
- Approved `cut-the-orchestrators-load-found-on-1122` (`coding-loop/FR-757`):
  same commit, no build wait.
- Draft `hold-a-change-from-its-spec-file`: its commits qualify unchanged.

### Options
Classify the tree (chosen); a flag from the command (rejected, D1); no
commit, a database row (rejected by FR-055's design).

### Load and time budget
One `diff-tree` and two metadata parses per orchestrator commit.

### Complexity
About 60 lines in Gatehouse.

### Resource bounds
None new.

### Recursion and re-entry
None.

### Failure and degraded mode
A classifier error runs the whole gate, as today.

### Security and tenancy
The narrow path needs both the actor and a tree that only changes loop
keys; an agent cannot use it.

### Public interface
One printed line, one verdict reason, one product setting.

### Observability
The verdict row names the change and keys.

### Second and third step
Apply the same path to `approve` commits once their checks are named.
