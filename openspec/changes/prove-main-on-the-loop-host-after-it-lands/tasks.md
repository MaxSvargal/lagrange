## 1. The push hook

- [x] 1.1 Write `testing/FR-1112/S1` to `S3` first in `ops/test/pre_push_hook_test.exs`, red while the hook asks for a prepush pass. Then rewrite `.githooks/pre-push` to run `mix openspec.check` for every push and `mix precommit` for a push to `main`, and update `docs/agents/gates.md`. Verify S1 to S3. Oracle: the hook on a push to `main` runs `openspec.check` then `precommit`, and on another branch `openspec.check` only.
  Fault-injection: `.githooks/pre-push` -- `mix precommit` replaced by `mix gatehouse.passed prepush HEAD`; ran, S1 failed, reverted, green. Separately `[ -n "$trunk" ]` replaced by `true`; ran, S3 failed, reverted, green.
  Caught-by: `testing/FR-1112/S1 a push to main runs openspec.check, then precommit` and `testing/FR-1112/S3 a push to another branch and a deletion of main run no precommit`.

## 2. The proof after the landing

- [x] 2.1 Write `deployment/FR-257/S1` to `S4` first in `packages/lagrange_host/test/loop_host_prepush_test.exs`, red with no hook. Then add `files/lagrange-green`, `templates/post-receive.j2`, the tasks in `prepush.yml` and `checkouts.yml` and the default by design D2 to D5. Verify S1 to S4 and the FR-256 scenarios in the same file. Oracle: a push of `main` to a real bare mirror creates `green` at its sha after a passing stub prepush, and leaves a marker with the log path after a failing one.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green` -- the `merge-base --is-ancestor` guard replaced by `false`; ran, S4 failed, reverted, green.
  Caught-by: `deployment/FR-257/S4 a green that is not an ancestor of the proved sha stays, and the marker says so`.

## 3. The red-main line

- [x] 3.1 Write `coding-loop/FR-238/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/status_test.exs`, red with no line. Then add `Status.red_main/1`, show it in `report/2` and `json/2` by design D6. Verify S1, S2 and the existing status tests. Oracle: a marker in the origin directory shows `Red main: <sha> <reason>`; none shows nothing.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/status.ex` -- the marker read replaced by `nil`; ran, S1 failed, reverted, green.
  Caught-by: `coding-loop/FR-238/S1 a marker in the mirror shows the sha and the log path`.

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate prove-main-on-the-loop-host-after-it-lands --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
