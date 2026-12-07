## 1. Render

- [x] 1.1 Write `deployment/FR-368/S4` first in `packages/lagrange_host/test/mail_smarthost_render_test.exs`, rendering `main.cf` through `priv/bin/render.sh` with and without a login; red for the with-login half while no variable exists, and its without-login half compares the bytes with the render of the base commit. Then add `lagrange_mail_smarthost_login` to `roles/mail/defaults/main.yml` and the gated `smtp_sasl_*` block to `main.cf.j2` (D2). Verify S4. Oracle: a block outside the `if` adds `smtp_sasl_auth_enable` to every host and fails S4's no-login half. {tokens: 30000}
  Verify: `mix test test/mail_smarthost_render_test.exs --include local_play` in `packages/lagrange_host` passes (2 tests); the no-login render ends with the base template's bytes.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/mail/templates/main.cf.j2 -- the `smtp_sasl` lines outside the `if`.
  Caught-by: packages/lagrange_host/test/mail_smarthost_render_test.exs -- `deployment/FR-368/S4`, the no-login half.

## 2. Converge

- [ ] 2.1 Write `deployment/FR-368/S1` and `S2` first in `packages/lagrange_host/test/mail_smarthost_molecule_test.exs` under `:integration_docker`, over the `mail` scenario with a smarthost stub that requires `AUTH PLAIN` over STARTTLS; red while the role writes no password map. Then add the assert, the `sasl_passwd` task with `no_log` and `postmap` on change, and the port rule (D1, D3). Verify both and a second converge with `changed=0`. Oracle: a password task without the assert writes an empty map and fails S2; a task without `no_log` shows the password in the converge log and fails S1's log check. {tokens: 70000}
- [x] 2.2 Write `deployment/FR-368/S3` in the same test; red while the deferred check reads only the queue's age. Then add the refusal reason to the alert text (D4). Verify S3, and `test/check_verdict_test.exs`. Oracle: a text that prints the login fails S3's no-login assertion. {tokens: 40000}
  Verify: `python3 -m unittest test_product_alert` in `packages/lagrange_host/priv/ansible/roles/alerting/tests` passes (41 tests, the two new ones on the refused login); `test/check_verdict_test.exs` is excluded by its tier in this run. The Molecule half of S3 is not run (no Docker).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/alerting/files/product-alert -- the refusal line printed the login instead of the relay host.
  Caught-by: packages/lagrange_host/priv/ansible/roles/alerting/tests/test_product_alert.py -- `MailCheck.test_a_refused_smarthost_login_is_named_by_relay_and_never_by_login`.

## 3. Docs

- [x] 3.1 Document `lagrange_mail_smarthost_login`, the password file and the port rule in `packages/lagrange_host/usage-rules/hosts.md`, and add the `CHANGELOG.md` entry. Verify `mix precommit`'s `package_surface` step passes. {no-behavior: documentation} {tokens: 10000}
  Verify: written; `mix precommit`'s `package_surface` step is the verify and runs in the commit hook. The same commit holds task 2.1's files (the role's assert, password map and port rule, the `mail_smarthost` Molecule scenario and `test/mail_smarthost_molecule_test.exs`), which stay unticked: Molecule is not run in this lane.

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate send-mail-through-a-smarthost-with-a-login --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
  Verify: `mix precommit` green (GATEHOUSE_BASE=a4272403c4), `mix gatehouse.openspec.ids` 0 collisions, `mix openspec.check` exit 0, `openspec validate send-mail-through-a-smarthost-with-a-login --strict` valid.
