## Context

See proposal.md - Why. What exists:

- `AshSandbox.EncryptedSecret` (`deps/ash_sandbox/lib/ash_sandbox/encrypted_secret.ex`):
  an Ash type, AES-256-GCM, stored as Base64 of `iv(12) <> tag(16) <> ct`,
  key from `config :ash_sandbox, AshSandbox.EncryptedSecret, key:` (`:41`),
  with `warm/0` (`:125`). Its moduledoc (`:43-52`) rejects `cloak` for a
  published library and asks to revisit "if a second encrypted attribute
  appears".
- Its users: `Lagrange.ModelAccess.Credential` (`lagrange_model_access/lib/lagrange/model_access/credential.ex:92`)
  and the hosting `ApplicationSecret` (`lagrange_hosting/lib/lagrange/hosting/application_secret.ex:137`).
  The key's config row, `SANDBOX_CREDENTIAL_KEY`, and boot check live in
  `lagrange_model_access/lib/lagrange/model_access/extension.ex:38-46` and
  `:106-113`, with a suite key at `:31`.
- `Lagrange.Hosting.ReencryptCredentials`
  (`lagrange_hosting/lib/lagrange/hosting/reencrypt_credentials.ex:1-110`)
  introspects every `EncryptedSecret` column of the product's domains and
  rewrites them from `:previous_key`, one transaction per table, reporting
  unreadable rows.
- The kernel stores the webhook secret in clear text, `sensitive?` only
  (`lagrange_kernel/lib/lagrange/webhooks/endpoint.ex:70-79`); deliveries
  read it in `signing_secrets/1` (`:191-195`); rotation copies it to
  `previous_secret` (`webhooks/changes/rotate_secret.ex:11-13`).
- The kernel's config rows and boot checks are declared in
  `Lagrange.PlatformKernel.config_keys/0` (`platform_kernel.ex:87`) and
  `boot_checks/0` (`:59`), the `Lagrange.Extension` callbacks.
- `lagrange_resource` extensions are separate Spark extensions a resource
  lists, e.g. `Lagrange.Resource.Effects`
  (`lagrange_resource/lib/lagrange/resource/effects.ex:55-63`).
- The kernel does not depend on `ash_sandbox`, `cloak` or `ash_cloak`.

## Goals / Non-Goals

**Goals:**

- Any product resource keeps a secret by declaration.
- One key, one cipher, one read path, one rotation command for the platform.
- The webhook secret stops being clear text.

**Non-Goals:**

- Moving `lagrange_model_access` and `lagrange_hosting` off
  `AshSandbox.EncryptedSecret` in this change (D5).
- Envelope encryption, per-tenant keys, a KMS.

## Decisions

**D1. A `lagrange_resource` extension, `Lagrange.Resource.Secrets`, with a
`secrets` section.** `secret :name` entities name existing attributes. A
transformer sets the attribute's type to `Lagrange.Resource.Secrets.Encrypted`
(the value type, `:string` or `:map`, is kept as the type's constraint),
`sensitive?: true`, `public?: false`, `select_by_default?: false`,
`filterable?: false` and `sortable?: false`. The type seals a value when it
is cast, so from the changeset on the record holds a
`Lagrange.Resource.Secrets.Sealed` (ciphertext and column, `Inspect`
redacted), never the plaintext: a read that selects the field returns the
sealed value to any actor, so no field policy is needed (changed during
task 1.2: a field policy would still leave the plaintext in the creating
action's own result). The same transformer fails the compile for an
unknown attribute or an unsupported type, since after it runs the original
type is gone.
Alternative: products write `attribute :x, Encrypted, sensitive?: true` by
hand. Rejected: four flags to remember per attribute is the kind of rule a
declaration should carry.
Enforcement: `platform/FR-283/S1` and `S2`, `platform/FR-281/S1`.

**D2. Same format as `AshSandbox.EncryptedSecret`, new owner.**
`Encrypted` stores Base64 `iv(12) <> tag(16) <> ct`, AES-256-GCM with a
random 12-byte IV per write, AAD the string `"<resource>.<attribute>"` so a
ciphertext cannot be moved between columns. A map value is JSON-encoded
first. Alternative: `ash_cloak` with a `Cloak.Vault` (the audit's
suggestion). Rejected (confirmed by the orchestrator on 2026-11-19): it adds `cloak`, `ash_cloak` and a vault
process to every product; key rotation, its main gain, is already covered
by the lifted reencrypt command; and the existing format keeps one tool for
both stores. See Options.
Enforcement: `platform/FR-279/S1` and `S2`.

**D3. `reveal/2` is the one read path.** `Lagrange.Resource.Secrets.reveal(record, field)`
reloads the field with `authorize?: false` when it is not loaded,
decrypts, emits `[:lagrange, :secret, :reveal]` with resource, field,
record id and the caller module from `__CALLER__` (a macro wrapper), and
returns `{:ok, value} | {:error, %Lagrange.Resource.Secrets.Error{}}`. The
error's `Exception.message/1` names resource and field, never the value.
`Inspect` for `Encrypted` values is `"**redacted**"`.
Enforcement: `platform/FR-281/S2`, `platform/FR-279/S2`.

**D4. The key is a kernel config row, `LAGRANGE_SECRET_KEY`.**
`PlatformKernel.config_keys/0` gains `{:lagrange_resource,
Lagrange.Resource.Secrets, [key: [type: :string, variable:
"LAGRANGE_SECRET_KEY", required_in: [:prod]], previous_key: [type: :string,
variable: "LAGRANGE_SECRET_PREVIOUS_KEY"]]}`, the same shape as the
model-access row; `boot_checks/0` gains `secret_key:`, which decodes the
key, checks 32 bytes and calls `Encrypted.warm/0`. The suite key is a fixed
constant in the kernel's test config. Alternative: reuse
`SANDBOX_CREDENTIAL_KEY`. Rejected (a separate key confirmed by the
orchestrator on 2026-11-19): it belongs to a package a product may
not include, and one key across stores widens a leak; D5 records the merge
path.
Enforcement: `platform/FR-280/S1` and `S2`.

**D5. The reencrypt command moves to `lagrange_resource`, generalized over
types.** `Lagrange.Resource.Secrets.Reencrypt` takes the
`ReencryptCredentials` algorithm and introspects attributes whose type is
`Encrypted`; `mix lagrange.secrets.reencrypt` runs it. `ReencryptCredentials`
stays for `AshSandbox.EncryptedSecret` until the model-access and hosting
stores move, which is a later change that swaps their attribute types to a
`secrets` declaration and deletes `ReencryptCredentials`.
Enforcement: `platform/FR-282/S1` and `S2`.

**D6. The webhook secrets become declared secrets, migrated in place.**
`Endpoint` lists the extension and `secrets do secret :secret; secret
:previous_secret end`. `signing_secrets/1` reveals both. `RotateSecret`
cannot copy the stored ciphertext, since its AAD names the `secret`
column; it reveals the current secret and writes the plaintext to
`previous_secret`, which the type encrypts under that column's AAD. The `register` and
`rotate_secret` actions return the generated secret once in action metadata
(today it is the attribute on the result). A data migration encrypts every
row through `Encrypted.dump/2` in one transaction per 1000 rows.
Enforcement: `webhooks/FR-007/S1` and `S2`.

### Reuse record

- `AshSandbox.EncryptedSecret`: its format and `warm/0` reused (D2); not
  depended on, since the kernel must not take `ash_sandbox`.
- `Lagrange.Hosting.ReencryptCredentials`: algorithm lifted (D5).
- `ash_cloak` / `cloak`: considered (D2), not adopted now.
- `Plug.Crypto.MessageEncryptor` (used by `lagrange_kernel/lib/lagrange/operators/totp.ex:62`):
  considered; its format carries a version prefix and Base64url and fits
  tokens, not columns that the reencrypt command must parse; not adopted.
- The model-access config row and boot check (`model_access/extension.ex:38-46`,
  `:106-113`): the template for D4.
- `Lagrange.Resource.Effects`'s extension layout: the template for D1.

## Risks / Trade-offs

- [The key is lost] -> every secret is unreadable; the boot check cannot
  help. The usage guide makes the key part of the host's backup
  (`deployment` vault), as `SANDBOX_CREDENTIAL_KEY` is today.
- [A product reveals in a log] -> `reveal/2` returns the value; a careless
  `Logger.info` still leaks it. `record-each-outside-exchange-redacted`
  masks known secrets in logs and errors.
- [Two key variables for one platform] -> accepted until D5's later change.

## Migration Plan

1. Release with the key set; the boot check refuses without it.
2. The data migration encrypts endpoint secrets in place.
3. Rollback: a down migration decrypts in place with the same key; the
   release before this change then reads clear text again.

## Open Questions

None. The format (D2) and the separate key (D4) were decided on
2026-11-19. The later merge of the model-access and
hosting stores onto this section is named in D5.

## Forward review

### Related changes

`mix gatehouse.openspec.related "encrypt secret credential key rotation"`:
`model-access/FR-037` and `FR-039` (organization keys, stored with
`AshSandbox.EncryptedSecret`, unchanged), `webhooks/FR-001` (signing and
rotation, extended by `webhooks/FR-007`), `encapsulate-the-sandbox-libraries`
(owns `SANDBOX_CREDENTIAL_KEY`, unchanged), `back-up-and-restore-the-platform`
D7 (the origin of `ReencryptCredentials`). Siblings:
`connect-an-organization-to-outside-providers` depends on this change;
`record-each-outside-exchange-redacted` masks what `reveal/2` returns.

### Options

One-way door: the stored format of every secret column and the `secrets`
declaration are stored data and a public interface.

Criteria, in order: no plaintext at rest; one way to declare; no new
dependency forced on products without secrets; rotation without data loss.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| A. Reuse the `EncryptedSecret` format in a `lagrange_resource` extension (chosen) | medium | one cipher call per reveal | own crypto code, kept small and reviewed | ~400 |
| B. `ash_cloak` with a `Cloak.Vault` | medium | same | a vault process and two deps in every product; a second format beside `ash_sandbox`'s | ~250 |
| C. Depend on `ash_sandbox` from the kernel | low | same | the kernel takes a package it does not otherwise need | ~150 |
| Choice | A | | | |

Switch if: a requirement for per-tenant keys or a KMS appears; then B's
vault abstraction pays, and the type's `dump/load` move behind a vault
with the same stored format for existing rows.

### Load and time budget

One AES-GCM operation per reveal or write, microseconds; reveal happens
once per outside call, not per request. The migration touches every
endpoint once; today's largest install holds tens of endpoints.

### Complexity

O(1) per value; the reencrypt command is O(rows with secrets).

### Resource bounds

No process. `warm/0` caches the decoded key in `:persistent_term`. The
reencrypt command holds one table transaction at a time.

### Recursion and re-entry

`reveal/2` may load the record once; it calls no action with effects.

### Failure and degraded mode

A missing key stops a production boot (`platform/FR-280`). A tampered or
foreign value fails that reveal only, with an error naming resource and
field; the caller's outside call fails as a permanent error, and other
records still work.

### Security and tenancy

The key never enters the repository or a log; the suite key is a test
constant. AAD binds a ciphertext to its column. Field policies forbid the
attribute to every actor, so an owner of the tenant cannot read it; only
platform code calling `reveal/2` can, and each reveal is recorded. Tenant
isolation of the owning resource is unchanged.

### Public interface

Consistent with the set's declarations (a `lagrange_resource` section, like
`effects do`, `Lagrange.Resource.Effects`):

```elixir
defmodule MyApp.Shipping.CarrierAccount do
  use Ash.Resource,
    domain: MyApp.Shipping,
    extensions: [Lagrange.Resource.Secrets]

  attributes do
    uuid_primary_key :id
    attribute :login, :string, allow_nil?: false, public?: true
    attribute :api_key, :string, allow_nil?: false
    attribute :tls, :map
  end

  secrets do
    secret :api_key
    secret :tls
  end
end
```

```elixir
# Lagrange.Resource.Secrets
@spec reveal(Ash.Resource.record(), atom()) ::
        {:ok, String.t() | map()} | {:error, Lagrange.Resource.Secrets.Error.t()}
@spec reveal!(Ash.Resource.record(), atom()) :: String.t() | map()
@spec declared(Ash.Resource.t()) :: [atom()]

# mix lagrange.secrets.reencrypt [--dry-run]
```

RESHER's provider connection and Axonn's model keys declare their secrets
the same way; Reelsberry's payout account token too. Connections in
`connect-an-organization-to-outside-providers` call `reveal/2` once per
outside call and pass the value into the provider's context.

The product writes: the attribute, one `secret` line, and a call to
`reveal/2` where it talks to the outside. It gets for free: encryption,
redacted inspect, field policies, the boot check, telemetry per reveal,
rotation, and backups that hold no plaintext.

Extension points: the value type (`:string` or `:map`); a product's own
telemetry handler on `[:lagrange, :secret, :reveal]` for audit. Compatibility:
resources without the section are unchanged; `AshSandbox.EncryptedSecret`
users are unchanged.

### Observability

Telemetry `[:lagrange, :secret, :reveal]` (count per resource and caller)
and `[:lagrange, :secret, :error]` (tamper or wrong key). The alarm is any
`:error` event; the reencrypt report names unreadable rows.

### Second and third step

Next: `connect-an-organization-to-outside-providers` stores credentials;
a later change moves `lagrange_model_access` and `lagrange_hosting` onto
`secrets` and deletes `ReencryptCredentials`. At 10x secrets, reveal cost
stays per call; rotation time grows linearly and runs offline.

### Grounding

`encrypted_secret.ex:41-52,125`, `reencrypt_credentials.ex:1-110`,
`model_access/extension.ex:31-46,106-113`, `webhooks/endpoint.ex:70-79,191-195`,
`webhooks/changes/rotate_secret.ex:11-13`, `platform_kernel.ex:59,87`,
`lagrange_resource/lib/lagrange/resource/effects.ex:55-63`, `operators/totp.ex:62`.
