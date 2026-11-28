## 1. Releases

- [ ] 1.1 Write the `prune` test of `packages/lagrange_host/test/release_rollback_depth_test.exs` first: after a deploy, deployed and staged directories no link names are gone and the ones the links name stay; red on `main`, which keeps five. Then make `LAGRANGE_KEEP_RELEASES` and `LAGRANGE_KEEP_STAGED` default to 0. Verify the test green. Oracle: a prune that removes everything fails on the pinned directories.
  Verify: 2026-11-28 `mix test test/release_rollback_depth_test.exs` green; with `release.sh` at the base the test failed (5 unreferenced kept). Skipped: pruning staged directories at activation, which the deploy user cannot remove; the next build prunes them.
  Fault-injection: the default is set back to 5.
  Caught-by: `packages/lagrange_host/test/release_rollback_depth_test.exs`.

## 2. Syslog

- [ ] 2.1 Write `packages/lagrange_host/test/base_logrotate_test.exs` first: the base role installs a logrotate file for rsyslog's files with `maxsize`, `compress` and `rotate`; red on `main`. Then add the file and its task to `roles/base/tasks/journal.yml`. Verify the test green.
  Verify: 2026-11-28 `mix test test/base_logrotate_test.exs` green; with `journal.yml` at the base the second test failed. Skipped: stopping rsyslog's duplicate.
  Fault-injection: the file drops `maxsize`.
  Caught-by: `packages/lagrange_host/test/base_logrotate_test.exs`.
