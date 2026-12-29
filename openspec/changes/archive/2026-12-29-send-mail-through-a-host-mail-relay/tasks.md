## 1. Relay adapter in the kernel

- [x] 1.1 Write `accounts/FR-085/S1` to `S3` first in `packages/lagrange_kernel/test/lagrange/mailer/relay_test.exs` against a `gen_smtp_server` stub on a free port whose session module answers from a per-test script; red while no adapter exists. Then add `gen_smtp` to `lagrange_kernel`'s `mix.exs` and `Lagrange.Mailer.Relay` over `Swoosh.Adapters.SMTP` with the answer table and `redact/1` (D7). Verify the three scenarios and `test/lagrange/mailer/unisender_go_test.exs`. Oracle: an adapter that returns gen_smtp's answer as is fails S2's `{:refused, 550, _}` match; an adapter left with gen_smtp's default retries makes the stub see the message more than once and fails S1's count; S2's log capture fails if the password appears in any reason. {tokens: 60000}
  Verify: written, not run (lane in no-check mode); the orchestrator runs `test/lagrange/mailer/relay_test.exs` and `unisender_go_test.exs`.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/mailer/relay.ex -- `verdict/1` returns gen_smtp's answer as is.
  Caught-by: packages/lagrange_kernel/test/lagrange/mailer/relay_test.exs -- (`accounts/FR-085/S2`).
- [x] 1.2 Write `accounts/FR-085/S4` first in the same file, calling `Lagrange.PlatformKernel.mailer(:prod)` with the Relay adapter configured and no password; red while `mailer/1` knows only UnisenderGo. Then add the four config rows to `config_keys/0` and the Relay clause to `mailer/1` (D7). Verify S4 and `test/lagrange/mailer_boot_check_test.exs`. Oracle: a clause that checks the username instead of the password passes a boot with no password and fails S4. {tokens: 25000}
  Verify: written, not run (lane in no-check mode); the orchestrator runs `relay_test.exs` (S4) and `mailer_boot_check_test.exs`.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_kernel.ex -- the Relay clause checks the username instead of the password.
  Caught-by: packages/lagrange_kernel/test/lagrange/mailer/relay_test.exs -- (`accounts/FR-085/S4`).

## 2. The `mail` role

- [x] 2.1 Write `deployment/FR-364/S4` first in `packages/lagrange_host/test/mail_role_molecule_test.exs` under `:integration_docker`, over the existing `default` scenario: no `postfix` or `opendkim` package, no `/etc/opendkim`, no `mail-deferred` check and no `LAGRANGE_MAIL_RELAY_` name in the release environment. Then add the `mail` role entry to `roles.exs`, its place in the `host` set, its defaults and the gated include (D1), and `lagrange_mail_env_secrets` in the platform role (D4). Verify S4 and `test/host_declaration_test.exs`. Oracle: a role listed without the gate installs Postfix on every host and fails S4's package check. {tokens: 40000}
  Verify: written, not run (lane in no-check mode); the orchestrator runs `test/mail_role_molecule_test.exs` (S4, the `default` scenario with `LAGRANGE_ROLE=mail`) and `test/host_declaration_test.exs`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/mail/tasks/main.yml -- the include without its `when:`.
  Caught-by: packages/lagrange_host/test/mail_role_molecule_test.exs -- (`deployment/FR-364/S4`).
- [x] 2.2 Add a Molecule scenario `mail` with a second container running `smtp-sink -d` as `lagrange_mail_relayhost`, rows `demo` (`demo.test`) and `shop` (`shop.test`); write `deployment/FR-364/S1` and `S2` in the same test. Then write the role's Postfix, SASL and OpenDKIM tasks and templates (D2, D3). Verify S1, S2 and a second converge with `changed=0`. Oracle: a password task without `creates:` rewrites the file on the second converge and fails S1's bytes check; `smtpd_sender_restrictions` without `reject_sender_login_mismatch` lets `shop` send as `demo.test` and fails S2; a `master.cf` that keeps `smtp inet` answers on port 25 and fails S2's connection check. {tokens: 110000}
  Verify: written, not run (lane in no-check mode); the orchestrator runs `test/mail_role_molecule_test.exs` (S1, S2 on the `mail` scenario: converge, idempotence with changed=0, verify). Decision: the upstream `smtp-sink` runs on loopback 2525 of the same machine, not a second container, since the Molecule runner drives one machine and `smtp-sink` ships with Postfix.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/mail/templates/main.cf.j2 -- `smtpd_sender_restrictions` without `reject_sender_login_mismatch`.
  Caught-by: packages/lagrange_host/test/mail_role_molecule_test.exs -- (`deployment/FR-364/S2`, the forged sender is relayed).
- [x] 2.3 Write `deployment/FR-364/S3` in the same test. Then add the two units to `lagrange_alert_watched_units` and the deferred-queue check to the alert script (D5). Verify S3 and `test/check_verdict_test.exs`. Oracle: a check that prints `postqueue -j`'s recipient field instead of its domain puts the address in the alert and fails S3's no-address assertion; a check that ignores `arrival_time` alerts on fresh mail and fails S3's resolve step. {tokens: 50000}
  Verify: written, not run (lane in no-check mode); the orchestrator runs `test/mail_role_molecule_test.exs` (S3 on the `mail` scenario), `test/check_verdict_test.exs` and `roles/alerting/tests/test_product_alert.py` (`MailCheck`). Decision: a stopped (inactive) relay unit raises `mail-down:<unit>` from `LAGRANGE_ALERT_MAIL_UNITS`, since the watched-units check alerts only on `failed`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/alerting/files/product-alert -- `deferred_domains` -- the recipient address instead of its domain.
  Caught-by: packages/lagrange_host/priv/ansible/roles/alerting/tests/test_product_alert.py -- `MailCheck.test_old_deferred_mail_alerts_by_domain_and_count_with_no_address` and `deployment/FR-364/S3`.

## 3. DNS records

- [x] 3.1 Write `deployment/FR-365/S1` and `S2` first in `packages/lagrange_host/test/host_mail_records_test.exs`, with a stub ssh that serves a public key file and a map resolver; red while no task exists. Then add `Mix.Tasks.Host.MailRecords` and its resolver behaviour (D6). Verify both scenarios. Oracle: a task that reads `<selector>.private` puts `PRIVATE KEY` in its output and fails S1; a DKIM comparison that keeps quotes and spaces reports a matching record as differing and fails S2's exit 0. {tokens: 45000}
  Verify: written, not run (lane in no-check mode); the orchestrator runs `test/host_mail_records_test.exs` (S1, S2). The test drives `LagrangeHost.MailRecords.check/3` with the stub ssh runner and the map resolver; `mix host.mail_records` prints its lines and exits 1 on any failure.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/mail_records.ex -- `LagrangeHost.MailRecords` `key/1` -- compare `p=` without removing quotes and spaces.
  Caught-by: packages/lagrange_host/test/host_mail_records_test.exs -- (`deployment/FR-365/S2`, the matching DNS reports DKIM as differing).

## 4. Docs

- [x] 4.1 Document `lagrange_mail`, `lagrange_mail_domain`, `mail_domain`, `lagrange_mail_hostname`, `lagrange_mail_relayhost`, the escrow note of the DKIM key and `mix host.mail_records` in `packages/lagrange_host/usage-rules/hosts.md`; document `Lagrange.Mailer.Relay` and its variables in `lagrange_kernel`'s usage rules; add both `CHANGELOG.md` entries. Verify `mix precommit`'s `package_surface` step passes. {no-behavior: documentation} {tokens: 15000}
  Verify: written, not run (lane in no-check mode); the orchestrator runs `mix precommit` (`package_surface`).

## 5. Gates

- [x] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate send-mail-through-a-host-mail-relay --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
  Verify: `mix gatehouse.openspec.ids` exit 0 (no collision); `openspec validate send-mail-through-a-host-mail-relay --strict` valid; `mix openspec.check` reports no finding on this change (it exits 1 on draft-status findings of other changes, on the base too); kernel tests for the change pass.
