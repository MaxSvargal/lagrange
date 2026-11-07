## 1. The checkout follows the mirror

- [x] 1.1 Write `deployment/FR-253/S1` to `S3` first in `packages/lagrange_host/test/loop_host_checkouts_test.exs`, red with no fast-forward step. Then add the fast-forward and the warnings to `roles/loop_host/tasks/repo.yml` by design D6. Verify S1 to S3. Oracle: the checkout's `HEAD` equals the mirror's `develop` in S1, and equals its old value with the named reason in each S2 case.
  Fault-injection: the clean-worktree check removed, and then the dirty case moves nothing only because `merge --ff-only` refuses.
  Caught-by: `loop_host_checkouts_test.exs`, which asserts the warning names `dirty`.

## 2. A failed setup does not fail the converge

- [x] 2.1 Write `deployment/FR-253/S4` first, red while the converge exits non-zero. Then register the setup, set `failed_when: false`, warn and write the stamp only on status 0, by design D7. Verify S4. Oracle: exit 0, a `warning:` with the account, repository and error, no stamp file, and a second converge runs the setup.
  Fault-injection: the stamp task runs whatever the status; the stamp-absent assertion fails.
  Caught-by: `loop_host_checkouts_test.exs`.

## 3. The probe

- [x] 3.1 Write `deployment/FR-253/S5` in `test/host_probe_loop_test.exs`, then compare the stamp with the digests in `priv/bin/probe-loop.sh` by design D8. Verify S5.
  Fault-injection: the comparison removed; the stale clone reads `ok`.
  Caught-by: `host_probe_loop_test.exs`.

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate fast-forward-a-loop-checkout-and-record-a-failed-setup --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
