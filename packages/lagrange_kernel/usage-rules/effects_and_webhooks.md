# Effects and webhooks

## The platform is the effects outbox

```elixir
config :lagrange_resource, effects_outbox: Lagrange.Outbox
```

- Declare a side effect on the resource (`lagrange_resource:effects`).
  `Lagrange.Outbox` records it in the action's transaction and its
  worker runs it on the `:effects` queue after the commit.
- A failed run is retried up to its `retry:` count and then stays for an
  operator: `Lagrange.Outbox.retry_run/2` or `Lagrange.Outbox.discard_run/2`.
  Never delete a run.
- Ask whether an effect ran with
  `Lagrange.Outbox.recorded?(effect, key, tenant_id)`. Pass the tenant for
  an effect recorded per tenant: a `nil` tenant raises for such an effect,
  so a check never reads another tenant's row (platform/FR-140).
- List the external calls the check must find under
  `config :lagrange_resource, effects_check: [external: [...]]`.

## Outbound webhooks

```elixir
{:ok, _deliveries} =
  Lagrange.Webhooks.publish(tenant_id, "report.ready", %{"project_id" => project_id})
```

- Publish inside the transaction of the change that caused the event, so
  the event exists exactly when the change does.
- An event type must be in a catalogue:
  `config :lagrange_kernel, Lagrange.Webhooks, catalogues: [MyApp.WebhookEvents]`, where
  `MyApp.WebhookEvents.event_types/0` returns the type strings.
- `data` is a JSON map. Never put a secret or a person's private content
  in it.
- A tenant registers its endpoints with `Lagrange.Webhooks.register_endpoint/4`;
  an endpoint URL is checked with `Lagrange.Http.Destination` before any
  delivery.

## Inbound webhooks

```elixir
defmodule MyApp.Inbound.Acme do
  @behaviour Lagrange.Webhooks.Inbound

  @impl true
  def verify(raw_body, headers, secret), do: MyApp.Acme.verify(raw_body, headers, secret)

  @impl true
  def normalize(payload), do: Map.take(payload, ["id", "type", "data"])

  @impl true
  def idempotency_key(payload), do: payload["id"]

  @impl true
  def handle(event), do: MyApp.Acme.apply_event(event)
end
```

- Declare the source in the product's `inbound` section, and add its
  secret under `config :lagrange_kernel, Lagrange.Webhooks.Inbound, sources:
  %{"acme" => [module: MyApp.Inbound.Acme, secret: secret]}`.
- `verify/3` sees the raw body. Never parse before verifying.
- `idempotency_key/1` must be the provider's event id, so a redelivery is
  stored once and handled once.
- `handle/1` runs after the commit, from the outbox. Make it safe to run
  twice.
- Implement `available?/0` to answer 404 while the source is switched off.
