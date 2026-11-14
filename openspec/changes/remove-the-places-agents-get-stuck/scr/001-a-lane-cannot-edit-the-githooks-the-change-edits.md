# SCR-001: a lane cannot edit the `.githooks/**` files this change edits

Status: accepted

## Trigger

Signature: contradiction
Criterion: `verification/FR-1100` (S1 to S3), `verification/FR-1102/S2`,
and the `.githooks` half of tasks 1.1, 2.1 and 3.2
Iterations affected: 1 (task 1.1)
Cost to date on this criterion: $0.00

## Current text

> Then add `packages/gatehouse/priv/githooks/commit-msg-repair` by
> design D1 and call it from `.githooks/commit-msg` before the checks
> (the approval of this change is the person's leave to edit
> `.githooks/**`).

and task 2.1: "add `packages/gatehouse/priv/githooks/pre-commit` by
design D2 and `.githooks/pre-commit` that calls it".

## Why the loop cannot satisfy it

The lane ran as a subagent of an orchestrator session rooted in another
checkout. That session's `PreToolUse` hook
(`.claude/hooks/protected_paths.sh`, list `config/readonly_paths.txt`)
refuses every `Write` or `Edit` whose path matches `(^|/)\.githooks/`,
and every `Bash` command that writes to such a path, whatever the
checkout and whatever the change says. The hook has no notion of a
change's leave: approval of a protected edit is open only to the main
session (`approve` with `--commit` is refused to a subagent). The
first edit of `.githooks/commit-msg` was refused with "Protected path
... the agent does not change it; if it is wrong, write an SCR". Going
around the hook through a shell is the bypass the rule forbids.

Everything else of the two tasks is built and tested:

- `packages/gatehouse/priv/githooks/commit-msg-repair`, `fix-line` and
  `priv/refusal_fixes.tsv` (D1, D3).
- `packages/gatehouse/test/gatehouse/commit_msg_repair_test.exs`, S1 to
  S3. It copies the repository's own `.githooks/commit-msg` into its
  fixture, so it skips with this SCR's number until the hook calls the
  repair, and runs by itself once it does.
- Run against the patched hook (`001-commit-msg-hook.patch`), the file
  passes 3 of 3 and `commit_msg_text_test.exs` 3 of 3. Against the hook
  as it is, S1 and S3 fail. Both oracles of task 1.1 fail as the task
  says: `fmt -w 72` over the body fails S2, a repair that cuts the
  subject fails S3.
- `packages/gatehouse/priv/githooks/pre-commit` (D2), with
  `packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs`
  passing `verification/FR-1101/S1` to `S3` over a fixture project whose
  hooks are the ones gatehouse ships. A product gets the hook from
  `mix setup` today; only Lagrange's own `.githooks/pre-commit`, which
  calls it (`001-pre-commit-hook.patch`), is missing.
- `verification/FR-1102/S2` (task 3.2) is in the same test file, one
  `describe` per hook, each skipping with this SCR's number until its
  hook is wired. Against both patches it passes 2 of 2, with every
  `commit_msg.*` and `pre_commit.*` key of the table refused by a
  commit or named as repaired first. Against the hook as it is, the
  commit-msg half fails, and the task's oracle (the fix line printed
  before each finding) fails both halves.

## Fault layer

Plan

The plan takes the change's approval as the leave to edit `.githooks/**`.
The harness the lane runs under does not read approvals: only the main
session or the person can write those paths. The code and the tests are
done; the edit of two protected files is not the lane's to make.

## Proposed replacement

> The person or the orchestrator's main session applies
> `person/001-001-commit-msg-hook.patch` (`git apply`) to `.githooks/commit-msg`,
> and, after task 2.1, adds `.githooks/pre-commit` as given in
> `person/002-001-pre-commit-hook.patch`. The lane builds every other part of
> tasks 1.1, 2.1 and 3.2, and those tasks are ticked in the commit that
> applies the patches, once the skipped scenarios run green.

## Behavior change?

**NO**

The patches are the edits the tasks describe, unchanged. Only who makes
them changes: the main session instead of the lane.

## Blast radius

contained
Capabilities affected: verification

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/verification/spec.md
- [x] tasks.md: a `Deferred:` line under 1.1, 2.1 and 3.2 names this SCR
- [x] tests for `verification/FR-1100/S1` to `S3` and `FR-1102/S2`: none; each
  `describe` skip lifts itself when its hook is wired

## Alternatives considered

- Write `.githooks/commit-msg` through a shell command the hook does not
  parse: rejected, it is the bypass the protected-path rule exists to
  stop, whatever the change's text says.
- Call the repair from gatehouse's own `priv/githooks/commit-msg` and
  point `core.hooksPath` there: rejected, it changes how `mix setup`
  installs hooks for every checkout, which no task of this change asks
  for, and `.githooks/commit-msg` would still hold the old checks.
- Teach the protected-path hook to read a change's leave: rejected for
  this lane, the hook lives in the other checkout's `.claude/hooks/`,
  which is protected too; it is a decision for the person, and the
  approach of `keep-agent-hooks-on-their-own-checkout` (a Lagrange
  session runs Lagrange's hooks) removes the case where it arises.

## Decision

By: orchestrator
Date: 2026-11-06
Rationale: Decided 2026-11-06: accepted as proposed, by the orchestrator under
standing permission 3 and the approval of this change. The orchestrator
applied `001-commit-msg-hook.patch` to `.githooks/commit-msg` and added
`.githooks/pre-commit` from `001-pre-commit-hook.patch`, unchanged;
both match the files the lane tested against byte for byte. With them
in place the skipped scenarios run: `commit_msg_repair_test.exs` and
`githooks_pre_commit_test.exs` pass 8 of 8 and
`commit_msg_text_test.exs` 3 of 3, none skipped. Each check of the old
commit-msg hook was run against the old and the new hook in a fixture
repository: every refusal that needs judgment (an empty subject, one
over 72, a subject ending in `..`, the past tense, a placeholder, a
non-blank line 2 and Cyrillic) is still refused, now ending with its
`fix:` line. A single final period, a lowercase subject and a wide
body are repaired instead of refused, as `verification/FR-1100/S1`
requires. Merge subjects stay exempt, and messages the old hook passed
still pass. Lagrange had no `pre-commit` hook before, so it had no
earlier refusals to keep. Tasks 1.1, 2.1 and 3.2 are ticked in the
commit that adds the hooks.
