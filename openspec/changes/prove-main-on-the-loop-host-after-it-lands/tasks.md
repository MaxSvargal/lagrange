## 1. The push hook

- [x] 1.1 Write `testing/FR-1112/S1` and `S2` first in `ops/test/pre_push_hook_test.exs`, red while the hook asks for a prepush pass. Then rewrite `.githooks/pre-push` to run `mix openspec.check` for every push and update `docs/agents/gates.md`. Verify S1 and S2. Oracle: the hook on a push to `main` with no record exits 0 and runs only `openspec.check`.
  Fault-injection: `.githooks/pre-push` -- `exec mix openspec.check` replaced by `mix gatehouse.passed prepush HEAD`; ran, S1 failed, reverted, green.
  Caught-by: `testing/FR-1112/S1 a push to main runs openspec.check only`.

## 2. The proof after the landing

- [x] 2.1 Write `deployment/FR-257/S1` to `S4` first in `packages/lagrange_host/test/loop_host_prepush_test.exs`, red with no hook. Then add `files/lagrange-green`, `templates/post-receive.j2`, the tasks in `prepush.yml` and `checkouts.yml` and the default by design D2 to D5. Verify S1 to S4 and the FR-256 scenarios in the same file. Oracle: a push of `main` to a real bare mirror creates `green` at its sha after a passing stub prepush, and leaves a marker with the log path after a failing one.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green` -- the `merge-base --is-ancestor` guard replaced by `false`; ran, S4 failed, reverted, green.
  Caught-by: `deployment/FR-257/S4 a green that is not an ancestor of the proved sha stays, and the marker says so`.

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec validate prove-main-on-the-loop-host-after-it-lands --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
