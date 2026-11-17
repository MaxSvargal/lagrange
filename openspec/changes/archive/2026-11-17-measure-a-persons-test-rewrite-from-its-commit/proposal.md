## Why

`Gatehouse.SourceRules.TestIntegrity` (`verification/FR-1002`, `packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex:100`) tells an
agent to "restore them, or have a person commit the rewrite". It then
diffs the whole lane against the merge-base, so after a person commits
the rewrite, every later agent task commit on the lane meets the same
finding again. Seen on 2026-11-17 on `lane/canary-after-landing`: a
person commit rewrote `ops/test/canary_test.exs`, and
`mix gatehouse.openspec.task_commit ... 1.2` as an agent still refused
with 42 assertion lines removed and 10 added against the base. The
advice the rule gives cannot be followed to the end.

## What Changes

- **A person's rewrite becomes the baseline for its file**
  (`verification/FR-1302`). For each test file, the rule finds the last
  commit between the base and HEAD that touched the file. When that
  commit carries a person's trailers, both the weakened check and the
  rewritten check measure the file from that commit instead of from the
  base. A later agent edit to the file is still measured, from the person
  commit.
- The check names the person commit it measured from, so the person who
  reviews the landing sees where a file's baseline moved.

## Non-Goals

- Proving a commit is a person's by anything stronger than its trailers:
  the repository has no such proof (design D2).
- Changing what an agent may do to a file no person commit touched, or
  the `Test-Rewrite:` path of `let-an-agent-rewrite-a-test-under-review`.
- Moving the base for any other check (`readonly`, `new_exports`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1302`. `verification/FR-1002`
  keeps its text; the new requirement states the baseline it measures
  from.

## Impact

- `gatehouse`: `Gatehouse.SourceRules.TestIntegrity` and `Gatehouse.Base`
  (a helper that names the last person commit touching a path).
- Every lane that a person helps with a test rewrite.

## Consumers

- Agent sessions in Lagrange and in products that install gatehouse; the
  lane protocol skill's line on person commits stays true.
