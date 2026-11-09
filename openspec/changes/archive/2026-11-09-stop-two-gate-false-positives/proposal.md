## Why

Two gate false positives hit on 2026-11-09. A diff that changes
`.githooks/pre-push` and adds a test for it in
`ops/test/pre_push_hook_test.exs` is refused by test_integrity as "an
existing test changed while no file under lib/ or priv/ did", though the
hook is the code under test. And a worktree rebased onto `origin/main`,
while the main checkout's `main` was not fast-forwarded, diffs against
the stale local `main`: commits already landed on origin count as the
work's, and test_integrity blocks on tests the branch never touched.

## What Changes

- A file under the repository's `.githooks/` directory counts as an
  implementation file for test_integrity (`verification/FR-1002`, new
  scenario S6).
- When `<base>@{upstream}` exists and contains the base, the base
  commit is where HEAD left the upstream (`verification/FR-1003`, new
  scenario S6).

## Non-Goals

- Any other directory counted as implementation.
- Fetching, or moving the local base ref.

## Impact

- `packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex`,
  `packages/gatehouse/lib/gatehouse/base.ex` and their tests.
- Capability: `verification`.

## Consumers

- Every check that reads `Gatehouse.Base`: read-only, task-ledger,
  test-integrity and the other diff checks. Cost: none; with no
  upstream, or an upstream that does not contain the base, the diff is
  the one it was.
  Escape hatch: `--base REF` or `base:` naming a ref without an
  upstream.
