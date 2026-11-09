## 1. The probe row

- [ ] 1.1 Write the test first in
  `packages/lagrange_host/test/host_converge_loop_probe_test.exs`:
  a fixture user unit whose `PathChanged` names another path makes
  the probe print a `fail` row naming both paths; the right path
  prints `ok`; a missing unit prints `fail`. Then add the row to the
  loop probe. Verify the three cases. Oracle: a probe that checks
  only that the unit is enabled passes `ok` and fails the wrong-path
  case.
- [ ] 1.2 Make `mix lagrange.loop status` show a failing row. Verify
  with a status test over the same fixture that the `fail` row is
  printed and the exit code is the one a failing probe row gives
  elsewhere.

## 2. Role tests off the real host

- [ ] 2.1 Audit `packages/lagrange_host/lib` and the roles under
  `priv/ansible` for every default that points under `/etc`,
  `/usr/local`, `/srv` or a real home; record the list in design.md
  or the task's note. Verify: the list is complete against `git grep
  -n -E '"/(etc|usr/local|srv)|user_home'` over those paths.
  {no-behavior: an audit; no logic}
- [ ] 2.2 For each default found, override it into the test's
  `tmp_dir` in every test that renders or runs it, starting with
  `lagrange_loop_pool_sudoers`. Verify with the guard of 2.3.
- [ ] 2.3 Add a guard test that runs the role tests with the real
  paths made unwritable (or watched) and fails when one is touched.
  Oracle: reverting the override of `lagrange_loop_pool_sudoers`
  fails the guard.

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec
  validate keep-host-probes-and-role-tests-off-the-real-host
  --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
