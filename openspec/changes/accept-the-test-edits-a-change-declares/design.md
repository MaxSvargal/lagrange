## Context

`TestIntegrity` compares the diff with the base and blocks an agent's
finding (`Gatehouse.Actor`). It does not know which change the diff
serves. The loop's task commits carry `Change:` and `Task:` trailers
(`Gatehouse.OpenSpec.TaskCommit`), and a loop branch is named
`loop/<change>/<run>`.

## Goals / Non-Goals

**Goals:** a task the person approved to edit tests passes the gate;
any other weakening still blocks.

**Non-Goals:** the review verdict; a person's commits.

## Decisions

- **D1. Three declarations, all approved text.** A task naming the path
  or glob, a contract scenario's `test:` file, or `test_edits:` in
  `.openspec.yaml`. *Alternative:* a new contract key. Rejected: a
  contract key needs a schema change and the scenario's `test:` already
  names the file.
- **D2. Read on the base.** The declaration is read with the change as
  the base holds it, so a diff that edits `tasks.md` to declare a file
  declares nothing for itself.
- **D3. Reported, then reviewed.** A declared finding takes the
  `verification/FR-1044` path, so a rewrite is still judged by someone
  other than the agent.

## Risks / Trade-offs

- [A broad glob in `test_edits:` excuses too much] -> each finding still
  opens a review item; a glob is approved by a person.
- [The change cannot be read] -> judged as today: blocks.

## Migration Plan

No data. Rollback: revert; declared findings block again.

## Open Questions

- Should a task's declaration cover only the task's own commits?
  Recommended: yes, the `Task:` trailer picks the task; a diff with no
  task trailer reads the change's union.

## Reuse record

- `Gatehouse.SourceRules.TestIntegrity`, `Gatehouse.Base`,
  `Gatehouse.OpenSpec.TaskCommit` trailers, the review item of
  `verification/FR-1044`.

## Forward review

### Related changes

- `let-an-agent-rewrite-a-test-under-review`: required.

### Options

Two-way door: one reader and one key.

### Load and time budget

One read of the change's files on the base per step run.

### Complexity

O(test files in the diff x declared globs).

### Resource bounds

None new.

### Recursion and re-entry

n/a.

### Failure and degraded mode

No readable change: today's rule.

### Security and tenancy

The declaration is approved text on the base; the agent cannot write it
for the commit under check.

### Public interface

Key `test_edits:`, the refusal words. Compatible.

### Observability

The step names each declared and each undeclared finding.

### Second and third step

A product's own gate preset reads the same declaration.

### Grounding

`packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex:1-30`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex:1-20`.
