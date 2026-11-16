## Why

On 2026-11-11 `mix gatehouse.openspec.task_commit` built an 83-character
subject: `Gatehouse.OpenSpec.TaskCommit.message/3` writes `CHANGE TASK:
TEXT` and `summary/1` caps only TEXT (at 50), so a long change name pushes
the subject past the 72 that `.githooks/commit-msg` enforces. The hook
refused and the agent wrote the commit by hand.

The change name and task number are already in the `Change:` and `Task:`
trailers, and a `git grep` over `packages/*/lib` and `ops/lib` finds no
reader that parses the subject; the readers (task ledger, parity check)
read the trailers. So the prefix is dropped rather than budgeted.

Metric: task commits written by hand after a `commit-msg` subject refusal
on a lane that used `task_commit`, counted in the friction ledger. Today 1;
the change worked when it is 0.

## What Changes

- The task commit subject is TEXT alone, cut at a word to 50 characters, so
  it fits the hook for any change name.
- A test runs `message/3` over every open change name, the longest
  included, and checks the subject is 72 characters or fewer: a platform
  generator satisfies its own hook's limits.
- No new gate step, no new setting.

## Non-Goals

- Changing the hook's limit or a shared source for it.
- Changing the trailers.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-237` drops the prefix and gains `S3`.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex`,
  its tests, the loop's test that quotes the subject
  (`packages/lagrange_loop/test/lagrange/loop/coder_prompt_test.exs`) and
  the lane protocol's "Task commit shape".
- Apps: gatehouse_openspec.

This change supersedes SCR-001 of `give-each-loop-role-a-versioned-skill`, which reports the same refusal; that SCR closes when this change lands.
