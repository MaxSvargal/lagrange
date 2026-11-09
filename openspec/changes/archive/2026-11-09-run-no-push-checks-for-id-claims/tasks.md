## 1. The hook

- [x] 1.1 Write `testing/FR-1112/S4` first in `ops/test/pre_push_claim_refs_test.exs`, red against the current hook. Then make `.githooks/pre-push` exit 0 before its checks when no pushed remote ref is under `refs/heads/` or `refs/tags/`. Verify S1 to S4. Oracle: a `refs/ids` push runs no mix command and exits 0; branch, tag and `main` pushes run what they ran.
  Fault-injection: `.githooks/pre-push` -- without `[ -n "$tree" ] || exit 0`; ran, S4 failed, restored, green.
  Caught-by: `testing/FR-1112/S4 a push of only claim refs runs no check`.

## 2. Gates

- [x] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate run-no-push-checks-for-id-claims --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
