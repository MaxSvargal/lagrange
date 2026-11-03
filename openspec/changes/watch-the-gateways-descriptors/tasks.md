## 1. The reader and the probe

- [x] 1.1 Add `product-descriptors` to the `platform` role and `lagrange_descriptor_units: []` to its defaults; verify `deployment/FR-213/S1`, `deployment/FR-213/S2`; oracle: a fake `/proc` with 8 of 10 descriptors open fails at 80%, and 7 of 10 passes.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/files/product-descriptors -- flipped `percent >= FAIL_PERCENT` to `percent > FAIL_PERCENT` in line/1
  Caught-by: packages/lagrange_host/test/descriptors_test.exs -- "a unit at 80% of its soft limit fails with its counts and nothing else"
- [x] 1.2 Read the reader's lines in `mix host.probe`; verify `deployment/FR-213/S1`; oracle: a stub runner's `fail descriptors:` line fails the task naming `mix host.logs ex-sandbox-gateway.service`.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/report.ex -- made next/4 name `mix host.probe` for a `descriptors:` item
  Caught-by: packages/lagrange_host/test/descriptors_test.exs -- "host.probe reports the reader's items and fails naming the unit's logs"

## 2. Hosting names the gateway

- [x] 2.1 Set `lagrange_descriptor_units` in hosting's `roles.exs`; verify `deployment/FR-213/S3`; oracle: the derived `extensions.yml` with and without hosting.
  Fault-injection: packages/lagrange_hosting/priv/ansible/roles/roles.exs -- set `lagrange_descriptor_units` to `[]`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/host_playbook_test.exs -- "only a product with hosting has its gateway's descriptors counted"

## 3. The alert

- [x] 3.1 Record the counts in the watch unit's `ExecStartPre=-+` and alert on them in `product-alert`; verify `deployment/FR-213/S4`; oracle: a series 400, 500, 500, 600, 800 of 1000 sends one warning then one critical escalation.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/alerting/files/product-alert -- raised the warning threshold from 50 to 60 in descriptor_level/1
  Caught-by: packages/lagrange_host/test/descriptors_test.exs -- "the alert warns at half the limit, escalates at 80% and reads only a fresh record"
