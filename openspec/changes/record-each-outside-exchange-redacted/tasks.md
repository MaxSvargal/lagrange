## 0. Contract

- [ ] 0.1 A person writes `contract.yaml` for this change from the draft the proposing lane left beside its hand-back (`Lagrange.Integrations.ExchangeLogEntry`, its attributes and actions, and the ten scenario rows), since an agent may not write a contract. Verify `openspec validate record-each-outside-exchange-redacted --strict` exits 0 with it. {no-behavior: a person step; contract text} {tokens: 3000}

## 1. The redactor

- [ ] 1.1 Write `platform/FR-285/S1` to `S3` first in `packages/lagrange_kernel/test/lagrange/http/redact_test.exs`, S3 as a StreamData property; red while no module exists. Then add `Lagrange.Http.Redact.redact/2` (D3). Verify the three scenarios. Oracle: a redactor that masks only the plain value leaves the URL-encoded "p%40ss+w0rd%2F1" and fails S1; one that drops sensitive keys instead of masking their values loses the key and fails S2's "keeps every other key". {tokens: 35000}

## 2. The log

- [ ] 2.1 Write `platform/FR-284/S1` and `S3` and `platform/FR-287/S1` and `S2` first in `packages/lagrange_kernel/test/lagrange/integrations/exchange_log_test.exs` with a Req test stub; then add the `Lagrange.Integrations` domain, `ExchangeLogEntry`, its migration, reads, policy and prune (D1, D5), and the `log:` option on `Lagrange.Http.request/3` (D4). Verify the four scenarios and `test/lagrange/http_test.exs` unchanged. Oracle: a read policy that checks only the actor's membership somewhere, not in the entry's tenant, lets P read O's entries and fails `FR-287/S2`. {tokens: 50000}
- [ ] 2.2 Write `platform/FR-284/S2` first; then write entries from a supervised task when the repo is in a transaction (D2). Verify S2 and the file's other scenarios. Oracle: an inline insert inside the caller's transaction is rolled back with it and fails S2. {tokens: 25000}
- [ ] 2.3 Write `platform/FR-286/S1` and `platform/FR-288/S1` first in `test/lagrange/integrations/exchange_redaction_test.exs`; then pass the returned error's reason and the size warning through `Redact` when `log:` is given (D4). Verify both scenarios with log capture. Oracle: masking the entry but not the returned error leaves the credential in the inspected error and fails `FR-286/S1`. {tokens: 25000}

## 3. Docs

- [ ] 3.1 Extend `packages/lagrange_kernel/usage-rules/storage_and_http.md` with "Logging an outside call": the `log:` context, which secrets and keys to pass, reads, retention, what the product writes versus gets; add the `CHANGELOG.md` entry. Verify `mix precommit`'s `package_surface` step passes. {no-behavior: documentation} {tokens: 8000}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate record-each-outside-exchange-redacted --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
