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
  write is forbidden.
- One active credential per tenant and provider. Rotate an active one in
  place; to replace a retired one, register a new one.
- `revoke_credential` (deliberate) and `expire_credential` (the provider
  ended it) are terminal. Never destroy a credential row, also not when a
  tenant is offboarded: the row is the evidence while the key still works at
  the provider.
- `funding_source` is who supplied the key (`:platform` or `:tenant`), not
  what funded a run. Do not use it as a run's funding.

## Keep the secret out of logs

- `secret` is encrypted at rest and `sensitive?`, so a loaded record prints
  redacted. A changeset in flight does not: never `inspect/1` or log a
  credential changeset or its `params`.
- Never pass a secret on a command line or through `Application` config.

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
  shown to the person who can fix it. Never fail the run over it.
- `CredentialProblem` carries no secret and no id; it is safe to show.
- `funding_credentials/3` reads only active keys; `any_status_credentials/3`
  reads retired ones too.

## Launches choose the key

A launch for a tenant with an active key runs on that key, on `:api`
whatever its tier binds, and is metered as the tenant's. When the provider refuses it, the key is retired, the refused
attempt is not metered, and the launch runs once more on the platform's
credential. Do not pick a key yourself before calling the engine.
