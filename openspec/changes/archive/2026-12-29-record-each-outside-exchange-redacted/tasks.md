## 1. The redactor

- [x] 1.1 Write `platform/FR-285/S1` to `S3` first in `packages/lagrange_kernel/test/lagrange/http/redact_test.exs`, S3 as a StreamData property; red while no module exists. Then add `Lagrange.Http.Redact.redact/2` (D3). Verify the three scenarios. Oracle: a redactor that masks only the plain value leaves the URL-encoded "p%40ss+w0rd%2F1" and fails S1; one that drops sensitive keys instead of masking their values loses the key and fails S2's "keeps every other key". {tokens: 35000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/http/redact_test.exs` (2 tests and 1 property: FR-285/S1, S2 and S3 green).
  Fault-injection: packages/lagrange_kernel/lib/lagrange/http/redact.ex -- only the plain and Base64 forms of a named secret masked, no URL-encoded form
  Caught-by: packages/lagrange_kernel/test/lagrange/http/redact_test.exs:27 -- "a secret in a query, a form body, a JSON body, a Basic header and a Base64 field is masked" (and the S3 property at :88)
  Fault-injection: packages/lagrange_kernel/lib/lagrange/http/redact.ex -- a sensitive key's value dropped to nil instead of masked
  Caught-by: packages/lagrange_kernel/test/lagrange/http/redact_test.exs:49 -- "sensitive headers and keys are masked without being named, and the rest is kept"

## 2. The log

- [x] 2.1 Write `platform/FR-284/S1` and `S3` and `platform/FR-287/S1` and `S2` first in `packages/lagrange_kernel/test/lagrange/integrations/exchange_log_test.exs` with a Req test stub; then add the `Lagrange.Integrations` domain, `ExchangeLogEntry`, its migration, reads, policy and prune (D1, D5), and the `log:` option on `Lagrange.Http.request/3` (D4). Verify the four scenarios and `test/lagrange/http_test.exs` unchanged. Oracle: a read policy that checks only the actor's membership somewhere, not in the entry's tenant, lets P read O's entries and fails `FR-287/S2`. {tokens: 50000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/integrations/exchange_log_test.exs test/lagrange/http_test.exs` (4 scenarios green, `http_test.exs` unchanged and green). The domain came with `connect-an-organization-to-outside-providers` 2.1; the reads take the organization as their first argument, `exchanges_for_message(tenant_id, message_ref)`, because the member check reads the organization from the action.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations/exchange_log_entry.ex -- the read policy authorizes any actor instead of a member of the organization read
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/exchange_log_test.exs:96 -- "a member of another organization reads none of them"
  Fault-injection: packages/lagrange_kernel/lib/lagrange/http.ex -- `request/3` with `log:` writes no entry
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/exchange_log_test.exs:61 -- "a refused call leaves one entry naming the organization, connection and message"
- [x] 2.2 Write `platform/FR-284/S2` first; then write entries from a supervised task when the repo is in a transaction (D2). Verify S2 and the file's other scenarios. Oracle: an inline insert inside the caller's transaction is rolled back with it and fails S2. {tokens: 25000}
  Verify: the exchange log, redaction, SMTP log, integrations and http test files, 40 passed. S2 runs the rolled back transaction on its own real pool, so the entry's write takes the sandbox's connection.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations/exchange_log.ex:49 -- the entry inserted inline inside the caller's transaction
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/exchange_log_test.exs:80 -- "a rolled back transaction around the call keeps its entry"
- [x] 2.3 Write `platform/FR-286/S1` and `platform/FR-288/S1` first in `test/lagrange/integrations/exchange_redaction_test.exs`; then pass the returned error's reason and the size warning through `Redact` when `log:` is given (D4). Verify both scenarios with log capture. Oracle: masking the entry but not the returned error leaves the credential in the inspected error and fails `FR-286/S1`. {tokens: 25000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/integrations/exchange_redaction_test.exs test/lagrange/integrations/exchange_log_test.exs test/lagrange/http_test.exs` (FR-286/S1 and FR-288/S1 green under `with_log`, the log and http files green). The size warning names only the port and the cap, so it carries no value to mask; the failure line a logged call writes is built from the masked reason.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/http.ex -- the logged call's returned error and warning keep the unmasked reason
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/exchange_redaction_test.exs:44 -- "an error carrying the credential is masked in what is returned and logged"
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations/exchange_log.ex -- the log context's `keys:` not passed to `Redact`
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/exchange_redaction_test.exs:74 -- "a fixture adapter logs by option, and the entry masks its key and its secret"

## 3. Docs

- [x] 3.1 Extend `packages/lagrange_kernel/usage-rules/storage_and_http.md` with "Logging an outside call": the `log:` context, which secrets and keys to pass, reads, retention, what the product writes versus gets; add the `CHANGELOG.md` entry. Verify `mix precommit`'s `package_surface` step passes. {no-behavior: documentation} {tokens: 8000}
  Verify: `mix gatehouse.surface` exits 0. It reports, without failing, the exports no other package names yet (`Lagrange.Http.Redact`, the `Lagrange.Integrations` readers) and one `Application` env read each in `integrations.ex`, `integrations/context.ex` and `integrations/exchange_log_entry.ex` through `Lagrange.Config`, as the kernel's other retention reads do.

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate record-each-outside-exchange-redacted --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
  Verify: `mix precommit` green on base 4c1f39507 (GATEHOUSE_BASE=origin/main), tree f78692fdefb3; `mix gatehouse.openspec.ids` 0 collisions; `mix openspec.check` exit 0; `openspec validate record-each-outside-exchange-redacted --strict` valid.
