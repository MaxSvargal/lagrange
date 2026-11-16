## 1. Serving a row (deployment)

- [x] 1.1 Write `deployment/FR-345/S3` first in `packages/lagrange_host/test/`, then add the `serve:` checks of D7 to `LagrangeHost.LoopRows.check/1`; verify S3 and the existing loop-row tests; oracle: letting a `generate` name through the credential regex only when it is uppercase still refuses `TOKEN_SIGNING_SECRET`.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/loop_rows.ex -- `generate?` also refused names the credential regex matches
  Caught-by: packages/lagrange_host/test/loop_serve_test.exs -- "a generate entry that is no env name is refused, and secret names pass" (TOKEN_SIGNING_SECRET refused)
- [x] 1.2 Add `roles/loop_host/tasks/serve.yml` (D1-D5): account, database and roles, generated secrets, basic-auth hash, Caddy site, firewall include, unit and slice; import it last in `tasks/main.yml`; render the templates in a test that asserts S1's Caddy site (basic auth, noindex, proxy target) and the unit's user and limits; oracle: a Caddyfile without `basic_auth` fails the render test.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/serve-site.caddy.j2 -- `basic_auth {` replaced by `route {`
  Caught-by: packages/lagrange_host/test/loop_serve_test.exs -- "the site asks for basic auth, says noindex and proxies to the row's port"
- [x] 1.3 Add `files/lagrange-serve` and its sudoers template (D6); write `deployment/FR-346/S1` and `S2` as a shell test with a fake release dir and a fake probe; oracle: skipping the swap back leaves `current` on the broken release in S2.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-serve -- `ln -sfn "$previous" "$current"` on a failed probe replaced by `:`
  Caught-by: packages/lagrange_host/test/lagrange_serve_script_test.exs -- "a release that never answers puts current back on the last one and exits 1"
- [x] 1.4 Extend the Molecule scenario the loop host uses (or add `loop_serve`) for S1 and S2 of FR-345: 401 without credentials, second converge unchanged; run it once.
  Verify: `mix test test/host_loop_molecule_test.exs --include integration_docker` in `packages/lagrange_host`, 2 tests, 0 failures (converge, idempotence, 401 with noindex, 200 with the generated credentials).
  Fault-injection: `lagrange-serve` reading the release as root (`as_caller` runs the command directly under sudo).
  Caught-by: Molecule verify "A release the loop owner cannot read is refused and nothing is installed".
  Found by the run: the basic-auth password was 88 characters, over bcrypt's 72 (now 64 hex characters, the S2 fake caddy refuses more); `postgresql_user` dropped `update_password` (now `no_password_changes`); `lagrange-serve` copied a caller-named directory as root (now read with the caller's rights).

## 2. Product deploy command (coding-loop)

- [x] 2.1 Write `coding-loop/FR-309/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/staging_test.exs`, then read `staging: [deploy:]` in `Lagrange.Loop.Config` and run it from `Lagrange.Loop.Staging` in place of `mix host.deploy` (D8); verify S1, S2 and the FR-045/FR-046 scenarios; oracle: rolling back after a failed product command fails S2.
  Verify: `mix test test/lagrange/loop/staging_test.exs` in `packages/lagrange_loop`, 18 tests, 0 failures.
  Fault-injection: rolling back whenever `deploy:` is set (`if product || rollback?(failure)`).
  Caught-by: `coding-loop/FR-309/S2` (`rollbacks(runs) == []` fails).

## 3. Docs and gates

- [x] 3.1 `packages/lagrange_host/usage-rules/hosts.md`: a short section on serving a row's staging.
- [x] 3.2 Run `mix precommit` and `mix openspec.check`.
  Verify: `mix precommit` green on lane/serve-host d1d6b878d and lane/serve-loop 4dfc29231; `mix openspec.check` green on the merged batch.
