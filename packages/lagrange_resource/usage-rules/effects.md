# Effects

An action's side effects are declared next to it, recorded in its
transaction through the outbox, and run after the commit.

## Declare the effect

```elixir
use Ash.Resource,
  domain: MyApp.Accounts,
  data_layer: AshPostgres.DataLayer,
  extensions: [Lagrange.Resource, Lagrange.Resource.Effects]

effects do
  effect(:send_invitation,
    on: [:invite, :reissue],
    run: MyApp.Accounts.Effects.SendInvitation,
    retry: 5
  )
end
```

```elixir
defmodule MyApp.Accounts.Effects.SendInvitation do
  @behaviour Lagrange.Resource.Effect

  @impl true
  def run(%{"id" => id}, %{key: key}) do
    MyApp.Mail.send_invitation(id, idempotency_key: key)
  end
end
```

- `on:` takes action names or the types `:create`, `:update`, `:destroy`.
  A generic action records its effect itself with
  `Lagrange.Resource.Effects.enqueue/4`.
- `key:` defaults to the primary key, `payload:` to `%{id, tenant_id}` and
  `when:` to always. Each takes an attribute name, a one-argument function
  of the record, or an expression; `payload:` also takes a two-argument
  function of the record and the changeset.
- `run/2` receives the payload with string keys. Hand `context.key` to the
  external service as its idempotency key: a run may be attempted more
  than once.
- An effect's name is unique across the platform.

## Never call out from inside a transaction

- HTTP, mail, a payment provider, object storage and subprocesses run in an
  effect, never in a change, validation, preparation or `after_action`.
- Never enqueue or deliver from `after_transaction`; declare an effect.
- `mix effects.check` reports each such call. The modules it looks for come
  from `config :lagrange_resource, :effects_check`, `external:` and
  `after_commit:`.

## Record by hand only where nothing declares it

```elixir
{:ok, _recorded_or_duplicate} =
  Lagrange.Resource.Effects.enqueue(record, :send_invitation, :reissue, key: "reissue-#{record.id}")
```

A second recording of one key answers `{:ok, :duplicate}`.

## Tests capture effects instead of running them

```elixir
import Lagrange.Resource.Effects.Testing

assert_effect(:send_invitation, key: invitation.id, tenant: tenant)
refute_effect(:send_invitation, key: other.id, tenant: tenant)
:ok = run_effects()
```

- Effects are recorded and not run until the test calls `run_effects/0`.
- A key counts only in its tenant. An effect recorded under a tenant takes
  `tenant:` (a tenant or its id); without it the assertion raises
  (`platform/FR-140`).
- Bind a fake for one effect with
  `Lagrange.Resource.Effects.bind(:send_invitation, fn _payload, _context -> :ok end)`.
  The binding holds in the calling process and the processes it starts.
