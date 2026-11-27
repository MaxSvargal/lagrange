## Why

A product that stores an organization's credentials for an outside service
(an SMS provider's login, an SMTP password, a marketplace API key) has no
platform way to keep them encrypted. Encryption exists only inside two
packages: `AshSandbox.EncryptedSecret`
(`deps/ash_sandbox/lib/ash_sandbox/encrypted_secret.ex`), used by
`lagrange_model_access` and `lagrange_hosting`, under their own key
`SANDBOX_CREDENTIAL_KEY`. The kernel's own webhook signing secret is stored
in clear text (`packages/lagrange_kernel/lib/lagrange/webhooks/endpoint.ex:70-79`).
That type's own moduledoc says to revisit it "if a second encrypted
attribute appears"; the provider connections of
`connect-an-organization-to-outside-providers` are that attribute, for
every product.

## What Changes

- **A `secrets` section for any resource.** `extensions:
  [Lagrange.Resource.Secrets]` with `secrets do secret :api_key end`
  encrypts the attribute with AES-256-GCM, marks it sensitive, keeps it out
  of default selects and forbids reading it through any action.
- **One read path.** `Lagrange.Resource.Secrets.reveal(record, :api_key)`
  decrypts for platform code, emits telemetry without the value, and is the
  only way to get the plaintext.
- **One platform key.** `LAGRANGE_SECRET_KEY`, a config row of the kernel; a
  production release refuses to start without it and names the variable.
- **Key rotation.** `mix lagrange.secrets.reencrypt` rewrites every
  declared secret column from the previous key to the current one, lifted
  from `Lagrange.Hosting.ReencryptCredentials`.
- **The webhook signing secret moves under it.** `Endpoint.secret` and
  `previous_secret` are declared secrets; existing rows are encrypted by a
  migration.

## Non-Goals

- An external KMS or HSM.
- Replacing `AshSandbox.EncryptedSecret` inside `lagrange_model_access` and
  `lagrange_hosting`; they may move later, see design D5.
- Per-tenant keys.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-279` to `platform/FR-283`.
- `webhooks`: adds `webhooks/FR-007`.

## Impact

- `lagrange_resource`: `Lagrange.Resource.Secrets` (extension, Ash type
  `Lagrange.Resource.Secrets.Encrypted`, `reveal/2`), the reencrypt task.
- `lagrange_kernel`: config row and boot check in
  `Lagrange.PlatformKernel`, `Lagrange.Webhooks.Endpoint` (secret
  attributes), one data migration, usage rules.
- Operators: a new required production variable `LAGRANGE_SECRET_KEY`.

## Consumers

- RESHER: `lib/resher/integrations/provider.ex` marks a provider's settings
  `secret?` (change 177) and needs this before it can store a login
  encrypted.
- Axonn: an organization's own model provider keys and webhook secrets.
- `connect-an-organization-to-outside-providers` stores connection
  credentials through this section.

Cost: one extension, one type, one task lifted, one migration, about 400
lines with tests.
Escape hatch: a resource that declares no `secrets` section is unaffected;
an operator who sets no key cannot run a production release, by design.
