# Credentials

An `Lagrange.ModelAccess.Credential` is a tenant's own key for one provider.
Its policies carry the tenant isolation: the row has no multitenancy
strategy, so every call needs a scope.

## Register, rotate and retire through the domain

```elixir
{:ok, scope} = Lagrange.Scope.for_tenant(tenant_id, actor: user)
tenant_ref = Lagrange.Scope.tenant_id(scope)

{:ok, credential} =
  Lagrange.ModelAccess.register_credential(
    %{tenant_ref: tenant_ref, provider: "anthropic", secret: secret, funding_source: :tenant},
    scope: scope
  )

{:ok, credential} = Lagrange.ModelAccess.rotate_credential(credential, %{secret: new_secret}, scope: scope)
{:ok, _retired} = Lagrange.ModelAccess.revoke_credential(credential, scope: scope)
```

- Always pass `scope:`. `tenant_ref` must equal the scope's tenant id or the
  write is forbidden. (advisory: the write policy refuses a mismatched scope at run time)
- One active credential per tenant and provider. Rotate an active one in
  place; to replace a retired one, register a new one.
- `revoke_credential` (deliberate) and `expire_credential` (the provider
  ended it) are terminal. Never destroy a credential row, also not when a
  tenant is offboarded: the row is the evidence while the key still works at
  the provider. (advisory: the destroy action is absent, a raw delete is not scanned)
- `funding_source` is who supplied the key (`:platform` or `:tenant`), not
  what funded a run. Do not use it as a run's funding.

## Keep the secret out of logs

- `secret` is encrypted at rest and `sensitive?`, so a loaded record prints
  redacted. A changeset in flight does not: never `inspect/1` or log a
  credential changeset or its `params`. (advisory: logging a changeset is not scanned)
- Never pass a secret on a command line or through `Application` config. (advisory: a command line or config value is not scanned)

## Report a problem, not a failure

```elixir
case Lagrange.ModelAccess.credential_problem(tenant_ref, "anthropic") do
  :ok -> :tenant_key
  :no_credential -> :platform_key
  {:credential_problem, %Lagrange.ModelAccess.CredentialProblem{status: status, detail: detail}} ->
    {:ask_the_owner, status, detail}
end
```

- A revoked or expired key is a credential problem naming the provider,
  shown to the person who can fix it. Never fail the run over it. (advisory: a run that fails over a credential is not scanned)
- `CredentialProblem` carries no secret and no id; it is safe to show.
- `funding_credentials/3` reads only active keys; `any_status_credentials/3`
  reads retired ones too.

## Launches choose the key

A launch for a tenant with an active key runs on that key, on `:api`
whatever its tier binds, and is metered as the tenant's. When the provider refuses it, the key is retired, the refused
attempt is not metered, and the launch runs once more on the platform's
credential. Do not pick a key yourself before calling the engine.

## The platform's ChatGPT sign-in for Codex

A tier bound to an `:openai` model runs the Codex CLI (`codex_cli`) on the
host's ChatGPT sign-in, never on an API key.

- The platform role installs `codex` at its pin (`lagrange_codex_cli_version`)
  beside `claude` in the host's agent CLI directory
  (`lagrange_agent_cli_prefix`/bin, on the service's `PATH`) when the host has
  none; one already there is left alone.
- Sign the host in once, as the service user, with a private `CODEX_HOME`:
  `CODEX_HOME=/var/lib/<product>/codex codex login`. Set
  `CODEX_AUTH_FILE=/var/lib/<product>/codex/auth.json` in the product's env
  file; unset, `codex_cli` is `:unauthenticated` and a tier with a Claude
  fallback runs on it.
- Keep the file under `/var/lib/<product>`: each launch copies it into the
  child's home and writes a refreshed copy back beside it, so its directory
  must be writable by the service.
- One sign-in per host. A refresh on one host invalidates the refresh token
  another host holds, so never copy one `auth.json` to two hosts. (advisory: a copied auth.json is on a host, not in the tree)
