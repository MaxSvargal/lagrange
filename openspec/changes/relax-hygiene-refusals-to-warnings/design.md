## Context

The refusals the proposal lists live in four shell hooks: `packages/gatehouse/priv/githooks/commit-msg`, `pre-commit`, `pre-push` and `packages/gatehouse_openspec/priv/claude_plugin/scripts/precommit.sh`. Each is a short branch that exits non-zero; turning it into a warning changes its exit and its message, not its check.

## Goals / Non-Goals

**Goals:** the hygiene findings of the proposal print with their fix and refuse nothing; the refusals the proposal keeps stay hard.

**Non-Goals:** as in the proposal's Non-Goals.

## Decisions

- A warning keeps the refusal's text and fix line, so a reader sees the same finding as before.
- `gates/FR-1998` and main's base-note subtraction (`gates/FR-066`, landed while this change was open): a branch push goes on with its findings printed; a draft head, still refused (`verification/FR-1429`), keeps the subtraction, so a finding the remote's main also has does not refuse it (merged in lane lgmerge-1220).

## Risks / Trade-offs

A finding that no longer refuses a commit or a branch push reaches the landing, where the gate still refuses it; the cost moves from the commit to the landing.

## Forward review

### Related changes

`mix gatehouse.openspec.related "hygiene refusal warning hook"` (2026-12-20) lists `judge-a-refused-task-commit-by-its-cause`, `keep-main-clean-at-each-landing`, `route-the-commit-hooks-gate-and-read-its-verdict-without-mix` and `end-every-gate-warning`: none relaxes a hook refusal, so this change neither extends nor depends on them. It supersedes the parts of `remove-the-places-agents-get-stuck`, `bound-a-commit-hooks-build-lock-wait` and `check-a-pushed-tree-once-and-retry-a-bare-failure` the proposal's Supersedes names.

### Options

Two-way door: each relaxed refusal is one exit status in a hook; restoring it is a one-line revert with its test.

### Load and time budget

No new work: each hook runs the same checks. The pre-push drops the retry of a bare failure, one `mix openspec.check` run less on a failing branch push. A held build lock waits up to six `GATEHOUSE_LOCK_WAIT_S` bounds (30 min at the default) instead of one.

### Complexity

Unchanged: each check is linear in the commit message, the staged files or the pushed trees.

### Resource bounds

The partly staged format writes one temporary file per such file, removed on exit. The build-lock wait holds the commit's process up to six bounds, then ends the step.

### Recursion and re-entry

Writing the formatted copy back to the index runs no hook. A warning starts no other gate.

### Failure and degraded mode

A finding prints as `warning:` with its fix and the commit or branch push goes on; the landing gate still refuses it. A staged copy the formatter cannot read is committed as staged with a warning.

### Security and tenancy

A hand-written `Approved-By:`, `readonly` and `test_integrity` for an agent, `forbidden_env`, `sobelow` and the tenancy steps stay refusals. `GATEHOUSE_PERSON_TASK` and `LAGRANGE_ORCHESTRATOR=1` grade the guards as the orchestrator, which reports instead of refusing; neither writes an approval.

### Public interface

Hook exit statuses and messages; the hooks' arguments and the environment they read keep their meaning. `GATEHOUSE_LOCK_WAIT_S` keeps its name, now one of six bounds.

### Observability

`hygiene_refusals_per_day`, from the hook warnings in the session logs, falls; landing refusals show what the warnings let through.

### Second and third step

The Non-Goals list: whole-tree hygiene and `base_red: :land` at commit, ceilings, `openspec.check` severities outside landing, the plan check's estimate, readonly on AST-unchanged edits, preflight's strict validate, `exclusive` claims.
