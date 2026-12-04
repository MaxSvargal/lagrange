## Why

When an organization's SMS or mail provider refuses a message, the person
who set the connection up asks "what did we send, what did it answer". The
platform's one outside-call path, `Lagrange.Http.request/3`
(`packages/lagrange_kernel/lib/lagrange/http.ex:29-38`), logs nothing but a
size warning and redacts nothing. Redaction exists four times, each for one
caller: `Lagrange.Mailer.UnisenderGo.Credential.redact/1`
(`mailer/unisender_go/credential.ex:85-93`), the engine's recording deny
list (`lagrange_engine/.../executor/recording/secrets.ex`), model access's
CLI tail (`lagrange_model_access/.../cli/redact.ex`) and hosting's publish
redaction. A product that talks to outside providers writes its own log
and its own masking; RESHER's change 08 needs both.

## What Changes

- **An exchange log.** A kernel resource keeps one entry per outside call
  made with a log context: organization, connection and message references,
  operation, a redacted summary of request and response, duration and
  outcome. The entry is written even when the caller's transaction rolls
  back.
- **Logging by option.** `Lagrange.Http.request(port, req, log: context)`
  writes the entry; a call without `log:` behaves as today.
- **One redactor.** `Lagrange.Http.Redact.redact/2`, a pure function, masks
  given secret values in plain, URL-encoded, Base64 and Basic-header forms,
  sensitive headers, and sensitive keys in JSON, form and query bodies. The
  error a logged call returns, and the platform's own log line, are masked
  with it too.
- **Reads for the organization.** Entries per connection and per message,
  newest first, for members of the organization; old entries pruned by
  declared retention (`platform/FR-026`).

## Non-Goals

- Logging calls a product makes without `Lagrange.Http`.
- Replacing the four existing redactors in this change; they may call the
  new one later.
- Screens for the log.
- The connection resource itself; that is
  `connect-an-organization-to-outside-providers`, which references entries
  by id.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-284` to `platform/FR-288`.

## Impact

- `lagrange_kernel`: new domain `Lagrange.Integrations` with resource
  `Lagrange.Integrations.ExchangeLogEntry` and migration;
  `Lagrange.Http.request/3` gains the `log:` option;
  `Lagrange.Http.Redact`; usage rules.
- Calls without `log:` are unchanged.

## Consumers

- RESHER: `lib/resher/integrations/exchange_log_entry.ex`,
  `lib/resher/integrations/log.ex` and `lib/resher/integrations/redact.ex`
  run this today.
- Axonn: calls to an organization's own model or webhook providers want the
  same "what did we send" view for its studio owners.

Cost: one resource, one pure module, one option on `request/3`, about 400
lines with tests.
Escape hatch: omit `log:`; no entry is written.
